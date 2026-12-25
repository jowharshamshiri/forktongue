# Working on forktongue

| Folder | Holds |
|---|---|
| `rack.toml.wstemplate` | The can's name, toolchain, description and needs. Each commit writes `rack.toml` from it, with the commit's version: change this file, not `rack.toml` |
| `rack.toml` | The can's manifest. `rack lock` writes `MODULE.bazel` and `BUILD.bazel` from it |
| `src/`, `specs/`, `proofs/` | The can's source, what its functions may do, and their proofs. `src/tables.rt` is generated |
| `conformance/` | The program that makes that file from Unicode's, the one that compares forktongue with it, and the standards' cases |
| `limits/` | A crate that proves that it only allocates, and calls every public function of forktongue |
| `tools/` | `bazel.sh`, which builds those programs from this repository, and `mutants.sh`, which breaks the can in many places and checks that each defect is found |

You need rack, the project tool of RattleRack, and its toolchain 0.3.58. Before a change is done:

```sh
rack lock && rack test        # every proof, and the tests
conformance/run.sh            # the table, every character, and the standards' cases
(cd limits && ../tools/bazel.sh build //:limits)   # callers can prove their limits
tools/mutants.sh /tmp/forktongue-mutants           # the tests find defects
```

The can holds the first three rows, `README.md`, `LICENSE` and `NOTICE`: `rack can list` shows what is in it.

## Move to another version of Unicode

The mapping table and unicoil have to be of the same version. The proof of `check_versions` in `src/lookup.rt` fails if they are not.

1. In `rack.toml.wstemplate`, take a unicoil of the new version, and change the version in the description. Run `rack lock`.
2. In `conformance/fetch.sh`, change the version in the address, and each SHA-256 after you have read the new file.
3. Change the version in `conformance/table/src/main.rt`, in `README.md` and in `NOTICE`, and the counts in `conformance/src/main.rt`.
4. Run `conformance/run.sh --table`, which writes `src/tables.rt` anew. It stops at anything that it does not know, such as a new status.
5. Run the four checks above.
