#!/bin/sh
#
# Test harness to verify that gen-webid-cert.sh is working
#
# The check functions below are called indirectly, by assert
# shellcheck disable=SC2329


# Avoid clobbering an existing key/certificate
if [ -e webid.pem ] || [ -e webid.p12 ]; then
    echo >&2 "Error: webid.pem or webid.p12 exists."
    echo >&2 "Please remove before running the test suite."
    exit 1
fi


failures=0

assert() {
 if eval "${1}"; then
   echo " ✓ ${2}"
 else
   echo " ✗ ${2}"
   failures=$((failures+1))
 fi
}


# Settings
name="Test User"
uri="http://example.com/test#id"
cn=""
genp12='N'
addtokeychain='N'

# Run the script
input="$name\n$uri\n$cn\n$genp12\n$addtokeychain\n"
output="$(printf '%b' "$input" | ./gen-webid-cert.sh 2>&1)"
result="$?"

# Verify that it worked
assert "[ '$result' -eq 0 ]" "Script returns status of 0"
assert "[ -e webid.pem ]" "Creates a file called webid.pem"

assert "echo '$output' | grep -Eq '<foaf:name>Test User</foaf:name>'" "RDF output contains <foaf:name>"

subject="$(openssl x509 -noout -subject -in webid.pem 2>&1)"
assert "echo '$subject' | grep -Eq '$name'" "Cert subject contains the user's name"

assert "openssl x509 -noout -text -in webid.pem | grep -q sha256WithRSAEncryption" "Cert is signed using SHA-256"

# Clean up any files we created
rm -f webid.pem webid.p12

# Run the script with a custom name
cn="Custom CN"
input="$name\n$uri\n$cn\n$genp12\n$addtokeychain\n"
output="$(printf '%b' "$input" | ./gen-webid-cert.sh 2>&1)"
result="$?"

# Verify that it worked
assert "[ '$result' -eq 0 ]" "Script returns status of 0"
assert "[ -e webid.pem ]" "Creates a file called webid.pem"

assert "echo '$output' | grep -Eq '<foaf:name>Test User</foaf:name>'" "RDF output contains <foaf:name>"

subject="$(openssl x509 -noout -subject -in webid.pem 2>&1)"
assert "echo '$subject' | grep -Eq '$cn'" "Cert subject contains the custom CN"

# Clean up any files we created
rm -f webid.pem webid.p12

# Run the script with a non-ASCII name
name="Siôn Llŷr"
cn=""
input="$name\n$uri\n$cn\n$genp12\n$addtokeychain\n"
output="$(printf '%b' "$input" | ./gen-webid-cert.sh 2>&1)"
result="$?"

# Verify that it worked
assert "[ '$result' -eq 0 ]" "Script returns status of 0"
assert "[ -e webid.pem ]" "Creates a file called webid.pem"

assert "openssl x509 -in webid.pem -outform DER | openssl asn1parse -inform DER | grep -F UTF8STRING | grep -qF ':WebID for $name'" "Cert subject contains the name as UTF-8"

# Clean up any files we created
rm -f webid.pem webid.p12

# Run the script with a name containing characters special to OpenSSL config files
name="Bob \"Builder\" \$mith #1"
cn=""
input="$name\n$uri\n$cn\n$genp12\n$addtokeychain\n"
output="$(printf '%b' "$input" | ./gen-webid-cert.sh 2>&1)"
result="$?"

# Verify that it worked
assert "[ '$result' -eq 0 ]" "Script returns status of 0"
assert "[ -e webid.pem ]" "Creates a file called webid.pem"

assert "openssl x509 -in webid.pem -outform DER | openssl asn1parse -inform DER | grep -F UTF8STRING | grep -qF ':WebID for $name'" "Cert subject contains the full name"

# Clean up any files we created
rm -f webid.pem webid.p12

# Run the script with a name and WebID containing characters special to XML
name="Tom & Jerry <TJ>"
uri="https://example.com/?a=1&b=2#me"
cn=""
input="$name\n$uri\n$cn\n$genp12\n$addtokeychain\n"
output="$(printf '%b' "$input" | ./gen-webid-cert.sh 2>&1)"
result="$?"

# Verify that it worked
assert "[ '$result' -eq 0 ]" "Script returns status of 0"
assert "[ -e webid.pem ]" "Creates a file called webid.pem"

assert "echo '$output' | grep -qF '<foaf:name>Tom &amp; Jerry &lt;TJ&gt;</foaf:name>'" "RDF output contains the escaped name"
assert "echo '$output' | grep -qF '<foaf:Person rdf:about=\"https://example.com/?a=1&amp;b=2#me\">'" "RDF output contains the escaped WebID"

# Clean up any files we created
rm -f webid.pem webid.p12

# Run the script with a name containing a backslash
name='Bob \new'
uri="http://example.com/test#id"
cn=""
output="$(printf '%s\n' "$name" "$uri" "$cn" "$genp12" "$addtokeychain" | ./gen-webid-cert.sh 2>&1)"
result="$?"

# Verify that it worked
assert "[ '$result' -eq 0 ]" "Script returns status of 0"
assert "[ -e webid.pem ]" "Creates a file called webid.pem"

assert "openssl x509 -in webid.pem -outform DER | openssl asn1parse -inform DER | grep -F UTF8STRING | grep -qF ':WebID for $name'" "Cert subject contains the backslash"
assert "printf '%s\n' '$output' | grep -qF '<foaf:name>$name</foaf:name>'" "RDF output contains the backslash"

# Clean up any files we created
rm -f webid.pem webid.p12

# Check that a missing name or WebID is reported as an error on stderr
errors="$(printf '\n' | ./gen-webid-cert.sh 2>&1 >/dev/null)"
result="$?"
assert "[ '$result' -ne 0 ]" "Fails when no name is given"
assert "echo '$errors' | grep -qF 'No name given'" "Reports a missing name on stderr"

errors="$(printf 'Test User\n\n' | ./gen-webid-cert.sh 2>&1 >/dev/null)"
result="$?"
assert "[ '$result' -ne 0 ]" "Fails when no WebID is given"
assert "echo '$errors' | grep -qF 'No WebID given'" "Reports a missing WebID on stderr"


# Clean up any files we created
rm -f webid.pem webid.p12


echo
echo "$failures tests failed"
exit $failures
