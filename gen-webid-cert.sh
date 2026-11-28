#!/bin/sh
#
# gen-webid-cert.sh: WebID Self-signed Certificate Generator
#
# This is free and unencumbered software released into the public domain.
# 
# Anyone is free to copy, modify, publish, use, compile, sell, or
# distribute this software, either in source code form or as a compiled
# binary, for any purpose, commercial or non-commercial, and by any
# means.
# 
# In jurisdictions that recognize copyright laws, the author or authors
# of this software dedicate any and all copyright interest in the
# software to the public domain. We make this dedication for the benefit
# of the public at large and to the detriment of our heirs and
# successors. We intend this dedication to be an overt act of
# relinquishment in perpetuity of all present and future rights to this
# software under copyright law.
# 
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
# EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
# MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
# IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
# OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
# ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
# OTHER DEALINGS IN THE SOFTWARE.
# 
# For more information, please refer to <http://unlicense.org/>
#

# Be safe about permissions
umask 077

# Prompt the user and read a line of input into a variable
# Usage: ask VARIABLE PROMPT
ask() {
  printf >&2 '%s' "$2"
  read -r "$1"
}

# Escape a value for use inside double quotes in an OpenSSL config file
conf_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

# Escape a value for use in XML text or a double-quoted XML attribute
xml_escape() {
  printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}

echo "WebID Self-signed Certificate Generator."
echo "This script will create a certificate and snippet of RDF for you."
echo

# Check that OpenSSL is available
command -v openssl >/dev/null 2>&1 || {
  echo >&2 "The scripts requires OpenSSL but it is not available. Aborting."
  exit 1
}

# Check that certificate already exists
if [ -e webid.pem ] || [ -e webid.p12 ]; then
    echo >&2 "webid.pem already exists."
    echo >&2 "Please delete it if you would like to create a new one."
    exit 1
fi

# Ask for certificate details
ask NAME "Please enter your name: "
[ -z "$NAME" ] && { echo "No name given, aborting."; exit 1; }
ask WEBID "Please enter your WebID [example: https://www.example.com/foaf.rdf#me]: "
[ -z "$WEBID" ] && { echo "No WebID given, aborting."; exit 1; }

DEFAULT_SUB=$(echo "WebID for $NAME" | sed "s|/|-|g")

ask SUBJECT "Please label this certificate [default: $DEFAULT_SUB]: "
SUBJECT=${SUBJECT:-$DEFAULT_SUB}

SUBJECT_CONF=$(conf_escape "$SUBJECT")
WEBID_CONF=$(conf_escape "$WEBID")

# Create an OpenSSL configuration file
OPENSSL_CONFIG=$(mktemp -q /tmp/webid-openssl-conf.XXXXXXXX) || {
    echo >&2 "Could not create temporary OpenSSL config file. Aborting."
    exit 1
}

cat <<EOF > "$OPENSSL_CONFIG"
[ req ]
default_md = sha256
default_bits = 2048
distinguished_name = req_distinguished_name
encrypt_key = no
string_mask = utf8only
x509_extensions = req_ext

[ req_distinguished_name ] 
commonName = Common Name (eg, YOUR name)
commonName_default = "$SUBJECT_CONF"
UID = A user ID
UID_default = "$WEBID_CONF"

[ req_ext ]
subjectKeyIdentifier = hash
subjectAltName = critical,@subject_alt
basicConstraints = CA:false
extendedKeyUsage = clientAuth
nsCertType = client

[ subject_alt ]
URI.1 = "$WEBID_CONF"
EOF

# Create the self-signed certificate as a PEM file
openssl req -new -batch -utf8 \
  -days 3650 \
  -config "$OPENSSL_CONFIG" \
  -keyout webid.pem \
  -out webid.pem \
  -x509

RESULT=$?

rm -f "$OPENSSL_CONFIG"

if [ "$RESULT" -ne 0 ]; then
    echo >&2 "Failed to create certificate. Aborting."
    exit 1
fi

# Display information about the certificate that was generated
openssl x509 -in webid.pem -noout -text

# Offer to convert to P12 format
ask DOP12 "Would you like to create a P12 file (for import into Firefox)? [y/N]"
if [ "$DOP12" = "y" ] || [ "$DOP12" = "Y" ]; then
    openssl pkcs12 -export -clcerts \
      -name "$SUBJECT" \
      -in webid.pem \
      -inkey webid.pem \
      -out webid.p12
fi

# Offer to load the certificate into Keychain on Mac OS X
command -v security >/dev/null 2>&1 && {
    ask DOIMPORT "Would you like to import the certificate into your Mac OS keychain? [y/N]"
    if [ "$DOIMPORT" = "y" ] || [ "$DOIMPORT" = "Y" ]; then
        security import webid.pem
    fi
}


# Display RDF/XML
MODULUS=$(openssl rsa -in webid.pem -modulus -noout | awk '{print substr($0,9)}')
EXPONENT=$(openssl rsa -in webid.pem -text -noout | awk '/Exponent/ { print $2 }')
NAME_XML=$(xml_escape "$NAME")
WEBID_XML=$(xml_escape "$WEBID")
echo
echo "Upload this RDF/XML to the location of your WebID:"
echo
echo "<?xml version=\"1.0\"?>"
echo "<rdf:RDF"
echo " xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\""
echo " xmlns:cert=\"http://www.w3.org/ns/auth/cert#\""
echo " xmlns:foaf=\"http://xmlns.com/foaf/0.1/\">"
echo "  <foaf:Person rdf:about=\"$WEBID_XML\">"
echo "    <foaf:name>$NAME_XML</foaf:name>"
echo "    <cert:key>"
echo "      <cert:RSAPublicKey>"
echo "        <cert:modulus rdf:datatype=\"http://www.w3.org/2001/XMLSchema#hexBinary\">$MODULUS</cert:modulus>"
echo "        <cert:exponent rdf:datatype=\"http://www.w3.org/2001/XMLSchema#integer\">$EXPONENT</cert:exponent>"
echo "      </cert:RSAPublicKey>"
echo "    </cert:key>"
echo "  </foaf:Person>"
echo "</rdf:RDF>"
echo
echo "Your certificate has been written to webid.pem in the current directory."
echo
