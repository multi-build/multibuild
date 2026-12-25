# Test common_utils

[ "$(abspath foo)" == "$PWD/foo" ] || ingest "abspath foo"
[ "$(abspath foo/bar)" == "$PWD/foo/bar" ] || ingest "abspath foo/bar"
[ "$(abspath /foo)" == "/foo" ] || ingest "abspath /foo"
[ "$(relpath $PWD/foo)" == "foo" ] || ingest "relpath foo"
[ "$(relpath foo/bar foo)" == "bar" ] || ingest "relpath foo/bar"
[ "$(realpath /foo)" == "/foo" ] || ingest "realpath /foo"

[ "$(lex_ver 2)" == "002000000" ] || ingest "lex_ver 2"
[ "$(lex_ver 2.1)" == "002001000" ] || ingest "lex_ver 2.1"
[ "$(lex_ver 2.1.4)" == "002001004" ] || ingest "lex_ver 2.1.4"
[ "$(lex_ver 2.1.4rc1)" == "002001004" ] || ingest "lex_ver 2.1.4"

[ "$(unlex_ver 002000000)" == "2.0.0" ] || ingest "unlex_ver 002000000"
[ "$(unlex_ver 003002012)" == "3.2.12" ] || ingest "unlex_ver 003002012"
# Not octal
[ "$(unlex_ver 003044099)" == "3.44.99" ] || ingest "unlex_ver 003044099"
[ "$(unlex_ver 003543012)" == "3.543.12" ] || ingest "unlex_ver 003543012"
[ "$(unlex_ver 003543012abc)" == "3.543.12" ] || ingest "unlex_ver 003543012abc"

[ "$(strip_ver_suffix 3.4.0rc1)" == "3.4.0" ] || ingest "unlex_ver strip suff 1"
[ "$(strip_ver_suffix 3.24.12a4)" == "3.24.12" ] || ingest "unlex_ver strip suff 2"

[ "$(is_function abspath)" == "true" ] || ingest "is_function abspath"
[ "$(is_function foo)" == "" ] || ingest "is_function foo"
bar=baz
[ "$(is_function bar)" == "" ] || ingest "is_function bar"

# Check function is not run in is_function. Thanks to Andrew Murray.
function rmfile {
    rm testfile
}

touch testfile
[ "$(is_function rmfile)" == "true" ] || ingest "is_function rmfile"
[ -f testfile ] || ingest "testfile removed during isfunction check"
rm testfile

rm_mkdir tmp_dir
[ -d tmp_dir ] || ingest "tmp_dir does not exist"
touch tmp_dir/tmp_file
rm_mkdir tmp_dir
[ -e tmp_dir/tmp_file ] && ingest "tmp_dir/tmp_file should have been deleted"
rmdir tmp_dir

# Test suppress command
function bad_cmd {
    echo bad
    return 1
}

function bad_mid_cmd {
    # Command returns 0, but errors in the middle
    echo ok for now
    false
    echo should be bad now
    return 0
}

function good_cmd {
    echo good
    return 0
}

# Store state of options including -e, -x
# https://stackoverflow.com/questions/14564746/in-bash-how-to-get-the-current-status-of-set-x
ORIG_OPTS=$-
set +ex
[ "$(suppress bad_cmd)" == "$(printf "Running bad_cmd\nbad")" ] \
    || ingest "suppress bad_cmd"
suppress bash -c '! false' &>/dev/null \
    || ingest "suppress cmd with space"
[ "$(suppress good_cmd)" == "Running good_cmd" ] \
    || ingest "suppress good_cmd"
[ "$(suppress bad_mid_cmd)" == "Running bad_mid_cmd" ] \
    || ingest "suppress bad_mid_cmd"
# Can't use pipes here, because of the effect on set -e behavior.
expected="$(printf "Running bad_cmd\nbad")"
actual="$(set -e; suppress bad_cmd)"
[ "$actual" == "$expected" ] || ingest "suppress bad_cmd set -e"
expected="$(printf "Running good_cmd")"
actual="$(set -e; suppress good_cmd)"
[ "$actual" == "$expected" ] || ingest "suppress good_cmd set -e"
expected="$(printf "Running bad_mid_cmd\nok for now")"
actual="$(set -e; suppress bad_mid_cmd)"
[ "$actual" == "$expected" ] || ingest "suppress bad_mid_cmd set -e"
# Reset options
set_opts $ORIG_OPTS

! expect_return 1 || ingest "Too few arguments"
! expect_return 1 good_cmd || ingest "unexpected success"
! expect_return 0 bad_cmd || ingest "unexpected failure"
expect_return 1 bad_cmd || ingest "fail with expected error 1"
! expect_return 2 bad_cmd || ingest "fail with unexpected error"
expect_return 0 good_cmd || ingest "succeed as expected"

cmd_notexit good_cmd || ingest
! cmd_notexit bad_cmd || ingest
! cmd_notexit exit 1 || ingest

[ "$(get_platform)" == x86_64 ] || \
    [ "$(get_platform)" == i686 ] || \
    [ "$(get_platform)" == aarch64 ] || \
    [ "$(get_platform)" == ppc64le ] || \
    [ "$(get_platform)" == s390x ] || \
    [ "$(get_platform)" == arm64 ] || \
    exit 1

# Crudest possible check for get_distutils_platform
expected=$(python -c "import distutils.util as du; print(du.get_platform())")
[ "$(get_distutils_platform)" == "$expected" ] || ingest "bad distutils platform"

# Test finding the hash for a library name
[ "$(LIBPNG_HASH=abc get_lib_hash libpng)" == "abc" ] || ingest "get_lib_hash libpng"
[ "$(ZLIB_NG_HASH=abc get_lib_hash zlib-ng)" == "abc" ] || ingest "get_lib_hash zlib-ng"
[ "$(get_lib_hash not-set)" == "" ] || ingest "get_lib_hash not-set"
[ "$(get_lib_hash 7zip)" == "" ] || ingest "get_lib_hash 7zip"

# Test checking the hash of an archive in fetch_unpack
function make_archive {
    # Create an archive, containing a file with the given text
    mkdir -p $(dirname $1) hash_pkg-1.0
    echo "$2" > hash_pkg-1.0/contents
    tar -czf $1 hash_pkg-1.0
    rm -r hash_pkg-1.0
}

function fetch_pkg {
    # Fetch and unpack the archive in tmp_hash, checking for the given hash
    (cd tmp_hash && ARCHIVE_SDIR=archives && fetch_unpack "file://$PWD/hash_pkg-1.0.tar.gz" "" "$1")
}

rm_mkdir tmp_hash
make_archive tmp_hash/hash_pkg-1.0.tar.gz good
good_hash=$(python -c "import hashlib; print(hashlib.sha256(open('tmp_hash/hash_pkg-1.0.tar.gz', 'rb').read()).hexdigest())")
wrong_hash=$(printf '%064d' 0)

expect_return 1 fetch_pkg $wrong_hash || ingest "wrong hash"
[ ! -e tmp_hash/hash_pkg-1.0 ] || ingest "unpacked with wrong hash"
expect_return 1 fetch_pkg ${good_hash:1} || ingest "hash that is too short"
[ ! -e tmp_hash/hash_pkg-1.0 ] || ingest "unpacked with hash that is too short"
# Only the unpacked directory should be in the output
[ "$(fetch_pkg $good_hash)" == "hash_pkg-1.0" ] || ingest "right hash"
[ "$(cat tmp_hash/hash_pkg-1.0/contents)" == "good" ] || ingest "not unpacked with right hash"
[ "$(fetch_pkg)" == "hash_pkg-1.0" ] || ingest "no hash"

# An archive that has already been downloaded should also be checked
make_archive tmp_hash/archives/hash_pkg-1.0.tar.gz bad
expect_return 1 fetch_pkg $good_hash || ingest "wrong archive in archive directory"
[ "$(cat tmp_hash/hash_pkg-1.0/contents)" == "good" ] || ingest "unpacked wrong archive"
[ "$(fetch_pkg)" == "hash_pkg-1.0" ] || ingest "no hash with archive in archive directory"
rm -r tmp_hash
