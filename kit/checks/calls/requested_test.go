package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"strconv"
	"strings"
	"testing"
)

// requestedReasons are all that checkCall may say against the requested
// mutants-all, held as a call check of verus-mutants-all: it runs on
// request only, so on neither presubmit nor postsubmit, and its foreach
// sets the shard variables, which no call line may allow. Every other
// rule of a call check holds: the kit's package, no services, no field
// this tool does not read, no other variable but VERUS_THREADS to the
// guest's CPUs, and make verus-mutants-all as a step read with
// certainty, with no other step before it.
var requestedReasons = []string{
	"its foreach vars: sets MUTANTS_SHARD, which the call line does not allow (`with MUTANTS_SHARD`)",
	"its foreach vars: sets MUTANTS_SHARDS, which the call line does not allow (`with MUTANTS_SHARDS`)",
	"the check runs on neither presubmit nor postsubmit",
	"the check runs only on request",
}

// shardsCover returns why a foreach's entries do not split the mutants
// into shards that together run each of them once, or nil: at least two
// entries, each setting MUTANTS_SHARD and MUTANTS_SHARDS and no other
// variable, every MUTANTS_SHARDS the number of entries, and the
// MUTANTS_SHARD values 1 to it, once each (mutants.sh runs mutant k in
// shard ((k-1) mod SHARDS)+1, so these cover every mutant).
func shardsCover(each foreach) error {
	n := len(each.Entries)
	if n < 2 {
		return fmt.Errorf("%d foreach entries, want at least 2 shards", n)
	}
	seen := map[int]bool{}
	for _, e := range each.Entries {
		keys := sortedKeys(e.Vars)
		if !reflect.DeepEqual(keys, []string{"MUTANTS_SHARD", "MUTANTS_SHARDS"}) {
			return fmt.Errorf("entry %s sets %v, want MUTANTS_SHARD and MUTANTS_SHARDS alone", e.Name, keys)
		}
		if e.Vars["MUTANTS_SHARDS"] != strconv.Itoa(n) {
			return fmt.Errorf("entry %s sets MUTANTS_SHARDS %q, want %d, the number of entries", e.Name, e.Vars["MUTANTS_SHARDS"], n)
		}
		k, err := strconv.Atoi(e.Vars["MUTANTS_SHARD"])
		if err != nil || k < 1 || k > n || strconv.Itoa(k) != e.Vars["MUTANTS_SHARD"] {
			return fmt.Errorf("entry %s sets MUTANTS_SHARD %q, want 1 to %d", e.Name, e.Vars["MUTANTS_SHARD"], n)
		}
		if seen[k] {
			return fmt.Errorf("entry %s runs shard %d again", e.Name, k)
		}
		seen[k] = true
	}
	return nil
}

// TestRequestedMutantsAll holds the kit's requested check template,
// kit/templates/.chainguard/requested/mutants-all.yaml, which a port
// copies into its .chainguard/ci. It lives apart from the template's
// .chainguard/ci, whose checks TestTemplateCalls holds to a call line for
// every kit target they run: a check that runs only on request cannot
// have one. Its fixture, testdata/requested.json, is what chainctl
// prints for the filled templates with that file added
// (kit/kit-calls-test.sh writes it with --update, and runs this test
// over its own chainctl's output, KIT_CALLS_REQUESTED). The test asks:
//   - mutants-all runs only on request, and checkCall says nothing
//     against it as a call check of verus-mutants-all but
//     requestedReasons;
//   - its shards cover every mutant once (shardsCover);
//   - the fixture's checks are the template's (testdata/templates.json)
//     and mutants-all, and the template's rules file still holds over
//     it, every rule ok.
func TestRequestedMutantsAll(t *testing.T) {
	fixture := filepath.Join("testdata", "requested.json")
	if f := os.Getenv("KIT_CALLS_REQUESTED"); f != "" {
		fixture = f
	}
	data, err := os.ReadFile(fixture)
	if err != nil {
		t.Fatal(err)
	}
	w, err := readWorkflow(data)
	if err != nil {
		t.Fatal(err)
	}
	j, ok := w.jobs["mutants-all"]
	if !ok {
		t.Fatalf("%s has no check mutants-all", fixture)
	}
	var cond when
	var each foreach
	if err := j.field("when", &cond); err != nil {
		t.Fatal(err)
	}
	if err := j.field("foreach", &each); err != nil {
		t.Fatal(err)
	}
	if !cond.Requested || len(cond.Changed) > 0 {
		t.Errorf("mutants-all's when is %+v, want requested only", cond)
	}
	got := checkCall(w, rule{kind: "call", check: "mutants-all", targets: []string{"verus-mutants-all"}})
	sort.Strings(got)
	if !reflect.DeepEqual(got, requestedReasons) {
		t.Errorf("checkCall against mutants-all as a call check of verus-mutants-all:\n got %q\nwant %q", got, requestedReasons)
	}
	if err := shardsCover(each); err != nil {
		t.Errorf("mutants-all's shards: %v", err)
	}

	tdata, err := os.ReadFile(filepath.Join("testdata", "templates.json"))
	if err != nil {
		t.Fatal(err)
	}
	if f := os.Getenv("KIT_CALLS_TEMPLATES"); f != "" {
		if tdata, err = os.ReadFile(f); err != nil {
			t.Fatal(err)
		}
	}
	tw, err := readWorkflow(tdata)
	if err != nil {
		t.Fatal(err)
	}
	want := append(append([]string{}, tw.names...), "mutants-all")
	sort.Strings(want)
	names := append([]string{}, w.names...)
	sort.Strings(names)
	if !reflect.DeepEqual(names, want) {
		t.Errorf("the fixture's checks are %v, want the template's and mutants-all: %v", names, want)
	}
	rulesPath := filepath.Join("..", "..", "templates", "ci", "kit-calls.rules")
	var out, errb bytes.Buffer
	code := run([]string{"-rules", rulesPath, fixture}, nil, &out, &errb)
	if code != 0 || errb.Len() != 0 || strings.Contains(out.String(), "FAIL") {
		t.Errorf("the rules template with mutants-all added: got code %d, stdout:\n%s\nstderr: %s\nwant 0, every rule ok", code, out.String(), errb.String())
	}
}

// TestShardsCover: each way a foreach can leave a mutant unrun, or run
// one twice, is refused.
func TestShardsCover(t *testing.T) {
	mk := func(vars ...map[string]string) foreach {
		var f foreach
		for k, v := range vars {
			f.Entries = append(f.Entries, struct {
				Name      string            `json:"name"`
				Vars      map[string]string `json:"vars"`
				Resources string            `json:"resources"`
				Network   json.RawMessage   `json:"network"`
				Timeout   string            `json:"timeout"`
			}{Name: fmt.Sprintf("e%d", k+1), Vars: v})
		}
		return f
	}
	s := func(k, n string) map[string]string { return map[string]string{"MUTANTS_SHARD": k, "MUTANTS_SHARDS": n} }
	for _, c := range []struct {
		name string
		each foreach
		want string
	}{
		{"two", mk(s("1", "2"), s("2", "2")), ""},
		{"three", mk(s("3", "3"), s("1", "3"), s("2", "3")), ""},
		{"one", mk(s("1", "1")), "1 foreach entries"},
		{"none", mk(), "0 foreach entries"},
		{"missing", mk(s("1", "3"), s("2", "3")), "want 2, the number of entries"},
		{"again", mk(s("1", "2"), s("1", "2")), "runs shard 1 again"},
		{"zero", mk(s("0", "2"), s("1", "2")), "want 1 to 2"},
		{"high", mk(s("1", "2"), s("3", "2")), "want 1 to 2"},
		{"padded", mk(s("01", "2"), s("2", "2")), "want 1 to 2"},
		{"other", mk(map[string]string{"MUTANTS_SHARD": "1", "MUTANTS_SHARDS": "2", "X": "y"}, s("2", "2")), "want MUTANTS_SHARD and MUTANTS_SHARDS alone"},
		{"noshards", mk(map[string]string{"MUTANTS_SHARD": "1"}, s("2", "2")), "want MUTANTS_SHARD and MUTANTS_SHARDS alone"},
	} {
		err := shardsCover(c.each)
		switch {
		case c.want == "" && err != nil:
			t.Errorf("%s: %v, want nil", c.name, err)
		case c.want != "" && (err == nil || !strings.Contains(err.Error(), c.want)):
			t.Errorf("%s: %v, want an error with %q", c.name, err, c.want)
		}
	}
}
