#!/bin/bash
# Copyright 2026 The forktongue contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that forktongue's tests find defects: breaks one thing in each of many copies of the can, and checks that the test named for
# it fails, or for a table that conformance/ finds what is named for it wrong. The copies are packages of one build, which runs
# JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those mutants. DATA names the folder with Unicode's
# files, as for conformance/run.sh. The tests run with proofs off, since no contract says what Unicode has.

set -euo pipefail
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
data=${DATA:-$root/conformance/data}
"$root/conformance/fetch.sh" "$data"
data=$(realpath "$data")
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
finders=()

is_wanted() { [ "$only" = "  " ] || [[ $only == *" $1 "* ]]; }

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# conformance NAME: the program of conformance/ for the copy.
conformance() {
  mkdir -p "$work/$1/conformance/src"
  cp "$root/conformance/src/main.rt" "$work/$1/conformance/src/"
  sed -E "s/^rattle_binary\($/&\n    proved = False,/; s|@forktongue//:forktongue|//$1:forktongue|" "$root/conformance/BUILD.bazel" \
    > "$work/$1/conformance/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source rest
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  rest=${source#*"$old"}
  [ "$rest" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ "${rest#*"$old"}" = "$rest" ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  is_wanted "$name" || return 0
  names+=("$name")
  finders+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

# table TABLE WRONG: two copies, in each of which one entry of the table differs: the third (or the last, if there are fewer) and
# the last. An integer differs by one, the last character of a text in one bit, and a name is another of the same table.
# conformance/ has to find what the pattern WRONG matches.
table() {
  local table=$1 wrong=$2 place name
  for place in third last; do
    name=${table,,}
    name=table-${name//_/-}-$place
    is_wanted "$name" || continue
    names+=("$name")
    finders+=("conformance:$wrong")
    copy "$name"
    conformance "$name"
    awk -v table="$table" -v place="$place" '
      function other(entry,    digits, bit) {
        if (entry ~ /^-?[0-9]+$/) return entry > 0 ? entry - 1 : entry + 1
        if (match(entry, /[0-9a-f]\}[^{]*$/)) {
          digits = "0123456789abcdef"
          bit = index(digits, substr(entry, RSTART, 1)) - 1
          return substr(entry, 1, RSTART - 1) substr(digits, (bit % 2 == 0 ? bit + 1 : bit - 1) + 1, 1) substr(entry, RSTART + 1)
        }
        if (entry ~ /^&/) return "&[Script::Unknown]"
        return ""
      }
      $0 ~ "^pub static " table ": " { inside = 1; print; next }
      inside && /^\];/ {
        # Commas inside brackets do not part entries.
        count = 0; depth = 0; entry = ""
        for (i = 1; i <= length(body); i++) {
          c = substr(body, i, 1)
          if (c == "[") depth++
          if (c == "]") depth--
          if (c == "," && depth == 0) { entries[++count] = entry; entry = "" } else if (c != " " || depth > 0) entry = entry c
        }
        chosen = place == "last" || count < 3 ? count : 3
        changed = other(entries[chosen])
        if (changed == "") for (i = 1; i <= count && changed == ""; i++) if (entries[i] != entries[chosen]) changed = entries[i]
        entries[chosen] = changed
        for (i = 1; i <= count; i++) print "    " entries[i] ","
        inside = 0; done = 1; print; next
      }
      inside { body = body $0; next }
      { print }
      END { exit !done }' "$root/src/tables.rt" > "$work/$name/src/tables.rt" ||
      { echo "error: src/tables.rt has no table $table" >&2; exit 1; }
    ! cmp -s "$root/src/tables.rt" "$work/$name/src/tables.rt" || { echo "error: $name changes nothing" >&2; exit 1; }
  done
}

cp "$root/MODULE.bazel" "$work/"
copy unbroken
conformance unbroken

# The table.
for table in TOP MIDDLE LEAF STEP CHARS; do
  table MAPPING_$table 'characters are mapped as the table says'
done

# Characters.
mutant page names_are_mapped_and_normalized lookup.rt 'code / 512' 'code / 1024'
mutant cell names_are_mapped_and_normalized lookup.rt 'code / 16 % 32' 'code / 16 % 16'
mutant several names_are_mapped_and_normalized lookup.rt 'return Mapping::Several(text);' 'return Mapping::Ignored;'
mutant ignored-kept names_are_mapped_and_normalized domain.rt 'Mapping::Ignored => {}' 'Mapping::Ignored => out.push(c),'
mutant disallowed-dropped characters_can_be_disallowed domain.rt 'Mapping::Valid | Mapping::Disallowed => out.push(c),
            Mapping::Ignored => {}' 'Mapping::Valid => out.push(c),
            Mapping::Ignored | Mapping::Disallowed => {}'
mutant not-normalized names_are_mapped_and_normalized domain.rt 'nfc(&mapped(domain))' 'mapped(domain)'
mutant disallowed characters_can_be_disallowed label.rt 'if !is_valid(c) {' 'if false {'

# Labels in Punycode.
mutant stands-for-ascii punycode_has_to_be_what_encoding_gives domain.rt '    if is_ascii(&label) {
        return Err(IdnaError::InvalidPunycode);
    }' ''
mutant not-ascii punycode_has_to_be_what_encoding_gives domain.rt '        if !c.is_ascii() {
            return Err(IdnaError::InvalidPunycode);
        }' ''
mutant decoded-not-normal punycode_has_to_be_what_encoding_gives domain.rt 'if !is_nfc(&text) {' 'if false {'
mutant twice-encoded punycode_has_to_be_what_encoding_gives label.rt '    if is_encoded(label) {
        return false;
    }' ''
mutant prefix names_go_both_ways domain.rt 'const PREFIX: &str = "xn--";' 'const PREFIX: &str = "xn-";'
mutant leading-mark a_label_does_not_begin_with_a_mark label.rt 'if general_category(label[0]).is_mark() {' 'if false {'

# Hyphens and host characters.
mutant hyphen-first hyphens_follow_the_rule label.rt "label[0] == '-' || label[label.len() - 1] == '-'" "label[label.len() - 1] == '-'"
mutant hyphen-last hyphens_follow_the_rule label.rt "label[0] == '-' || label[label.len() - 1] == '-'" "label[0] == '-'"
mutant hyphen-any hyphens_follow_the_rule label.rt 'rule == Hyphens::Any || label.len() == 0' 'label.len() == 0'
mutant hyphen-both hyphens_follow_the_rule label.rt "label[2] != '-' || label[3] != '-'" "label[2] != '-' && label[3] != '-'"
mutant hyphen-standard hyphens_follow_the_rule label.rt 'rule == Hyphens::NotAtEnds || label.len() < 4' 'label.len() < 4'
mutant hyphen-default hyphens_follow_the_rule domain.rt 'hyphens: Hyphens::NotAtEnds,' 'hyphens: Hyphens::Standard,'
mutant host-off a_host_has_letters_digits_and_hyphens label.rt 'if is_host && ' 'if false && '
mutant host-always a_host_has_letters_digits_and_hyphens label.rt 'if is_host && ' 'if '
mutant host-hyphen a_host_has_letters_digits_and_hyphens label.rt " && c != '-' {" ' {'
mutant host-default a_host_has_letters_digits_and_hyphens domain.rt 'host_characters: true, dns_lengths: true' 'host_characters: false, dns_lengths: true'

# Lengths.
mutant length-default dns_has_lengths domain.rt 'host_characters: true, dns_lengths: true' 'host_characters: true, dns_lengths: false'
mutant length-empty dns_has_lengths domain.rt 'has_dns_lengths && label.len() == 0' 'false'
mutant length-label dns_has_lengths domain.rt 'has_dns_lengths && label.len() > MAX_LABEL' 'false'
mutant length-label-more dns_has_lengths domain.rt 'has_dns_lengths && label.len() > MAX_LABEL' 'has_dns_lengths && label.len() >= MAX_LABEL'
mutant length-encoded dns_has_lengths domain.rt 'self.dns_lengths && text.len() > MAX_LABEL - PREFIX.len()' 'false'
mutant length-encoded-more dns_has_lengths domain.rt 'self.dns_lengths && text.len() > MAX_LABEL - PREFIX.len()' 'self.dns_lengths && text.len() >= MAX_LABEL - PREFIX.len()'
mutant length-name dns_has_lengths domain.rt 'self.dns_lengths && out.len() > MAX_DOMAIN' 'false'
mutant length-name-more dns_has_lengths domain.rt 'self.dns_lengths && out.len() > MAX_DOMAIN' 'self.dns_lengths && out.len() >= MAX_DOMAIN'
mutant length-shown dns_has_lengths domain.rt 'processed(domain, self, false)?' 'processed(domain, self, self.dns_lengths)?'
mutant limit-encode a_label_has_a_limit_without_those_of_dns punycode.rt 'if label.len() > MAX_ENCODE {' 'if false {'
mutant limit-encoded a_label_has_a_limit_without_those_of_dns punycode.rt 'if out.len() > MAX_DECODE {' 'if false {'
mutant limit-decode a_label_has_a_limit_without_those_of_dns punycode.rt 'if input.len() > MAX_DECODE {' 'if input.len() > 2 * MAX_DECODE {'
mutant limit-decode-less a_label_has_a_limit_without_those_of_dns punycode.rt 'if input.len() > MAX_DECODE {' 'if input.len() >= MAX_DECODE {'
mutant limit-label a_label_has_a_limit_without_those_of_dns domain.rt 'if text.len() > MAX_ENCODE && !is_ascii(&text) {' 'if false {'
mutant limit-ascii a_label_has_a_limit_without_those_of_dns domain.rt 'if text.len() > MAX_ENCODE && !is_ascii(&text) {' 'if text.len() > MAX_ENCODE {'

# Joiners.
mutant virama joiners_stand_where_they_change_the_text label.rt 'const VIRAMA: u8 = 9;' 'const VIRAMA: u8 = 8;'
mutant joiner-between joiners_stand_where_they_change_the_text label.rt 'c == JOINER || !joins_before' '!joins_before'
mutant joins-before joiners_stand_where_they_change_the_text label.rt ' || !joins_before(label, i)' ''
mutant joins-after joiners_stand_where_they_change_the_text label.rt ' || !joins_after(label, i + 1)' ''
mutant before-side joiners_stand_where_they_change_the_text label.rt 'kind == JoiningType::LeftJoining || kind' 'kind == JoiningType::RightJoining || kind'
mutant after-side joiners_stand_where_they_change_the_text label.rt 'kind == JoiningType::RightJoining || kind' 'kind == JoiningType::LeftJoining || kind'
mutant joiners-any joiners_stand_where_they_change_the_text label.rt 'if !joiners_are_allowed(label) {' 'if false {'

# Directions.
mutant bidi-none directions_do_not_mix domain.rt 'if !directions_are_allowed(label) {' 'if false {'
mutant bidi-always directions_do_not_mix domain.rt '    if is_bidi {' '    if true {'
mutant bidi-one-label directions_do_not_mix domain.rt 'is_bidi = is_bidi || is_right_to_left(label);' 'is_bidi = is_right_to_left(label);'
mutant bidi-first directions_do_not_mix label.rt 'if !is_right && first != BidiClass::LeftToRight {' 'if false {'
mutant bidi-left-in-right directions_do_not_mix label.rt 'BidiClass::LeftToRight => !is_right,' 'BidiClass::LeftToRight => true,'
mutant bidi-right-in-left directions_do_not_mix label.rt 'BidiClass::ArabicNumber => is_right,' 'BidiClass::ArabicNumber => true,'
mutant bidi-digits directions_do_not_mix label.rt '
            && !(has_european && has_arabic)' ''
mutant bidi-end-right directions_do_not_mix label.rt 'matches!(last, BidiClass::RightToLeft | BidiClass::ArabicLetter | BidiClass::EuropeanNumber | BidiClass::ArabicNumber)' 'true'
mutant bidi-end-left directions_do_not_mix label.rt 'matches!(last, BidiClass::LeftToRight | BidiClass::EuropeanNumber)' 'true'
mutant bidi-mark-last directions_do_not_mix label.rt 'if class != BidiClass::NonspacingMark {' 'if true {'
mutant bidi-empty directions_do_not_mix label.rt '    if label.len() == 0 {
        return true;
    }
    let first' '    if label.len() == 0 {
        return false;
    }
    let first'

# Punycode.
mutant adapt-first section_7_1_has_examples punycode.rt 'if is_first { delta / DAMP } else { delta / 2 }' 'delta / 2'
mutant adapt-points section_7_1_has_examples punycode.rt 'delta += delta / points;' ''
mutant adapt-skew section_7_1_has_examples punycode.rt 'const SKEW: u32 = 38;' 'const SKEW: u32 = 39;'
mutant threshold section_7_1_has_examples punycode.rt 'k - bias
' 'k - bias + 1
'
mutant digit section_7_1_has_examples punycode.rt "(digit - b'0') as u32 + 26" "(digit - b'0') as u32 + 25"
mutant capital punycode_alone_checks_nothing punycode.rt "b'A'..=b'Z' => Some((digit - b'A') as u32)," ''
mutant lone-hyphen punycode_alone_checks_nothing punycode.rt 'let mut at = 0;
    if plain > 0 {' "let mut at = if input.len() > 0 && input[0] == b'-' { 1 } else { 0 };
    if plain > 0 {"
mutant plain-any punycode_alone_checks_nothing punycode.rt '            if !byte.is_ascii() {
                return Err(IdnaError::InvalidPunycode);
            }' ''
mutant place section_7_1_has_examples punycode.rt '        place += 1;' ''
mutant delta-next section_7_1_has_examples punycode.rt '        delta = delta.checked_add(1).ok_or(IdnaError::LabelTooLong)?;
        n += 1;' '        n += 1;'
mutant message an_error_says_what_is_wrong error.rt 'IdnaError::LabelTooLong => "a label is too long"' 'IdnaError::LabelTooLong => "a label"'

[ ${#names[@]} -gt 0 ] || { echo "error: no mutant has such a name" >&2; exit 1; }
status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)
log_of() { echo "$work/bazel-testlogs/$1/forktongue_test/test.log"; }

# Bazel's status is 3 when only tests fail. A broken table may fail no test, and with those alone the status can be 0.
[ "$status" = 3 ] || [ "$status" = 0 ] || { echo "error: the build ended with $status: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:forktongue_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

# The conformance program of each copy that has one, JOBS at a time.
for package in "$work"/*/conformance; do basename "$(dirname "$package")"; done |
  xargs -P "${JOBS:-4}" -I '{}' sh -c "'$work/bazel-bin/{}/conformance/conformance' '$data' '$root/conformance/wpt' > '$work/{}/conformance.log' 2>&1 || true"
grep -x 'all are right' "$work/unbroken/conformance.log" > /dev/null ||
  { echo "error: conformance/ finds something wrong in the code as it is: see $work/unbroken/conformance.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  name=${names[i]}
  finder=${finders[i]}
  if [[ $finder == conformance:* ]]; then
    if grep -E "^wrong +[0-9]+ +(${finder#conformance:})\$" "$work/$name/conformance.log" > /dev/null; then
      echo "found   $name: conformance/ finds it"
    else
      echo "MISSED  $name: see $work/$name/conformance.log"
      missed=1
    fi
  elif grep -E "$finder.*(FAILED|failed)|(FAILED|failed).*$finder" "$(log_of "$name")" > /dev/null; then
    echo "found   $name: the test $finder fails"
  else
    echo "MISSED  $name: the test $finder does not fail: see $(log_of "$name")"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"
