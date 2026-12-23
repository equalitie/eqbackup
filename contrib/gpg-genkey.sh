#!/bin/bash
#
# Interactively generate the GPG key for a client host or for the secondary
# backup, and export it to gpg_keys/.

set -euo pipefail
umask 077

cd "$(dirname "$(readlink -f "$0")")/.."

read -rp "Is this run to generate the secondary server key (y/n) ? " varsecondary
case "$varsecondary" in
	y)
		varhostname="secondary"
		;;
	n)
		echo
		read -rp "What is the hostname (the inventory name) ? " varhostname
		;;
	*)
		echo "Please answer (y/n). Exiting ..."
		exit 1
		;;
esac

if [[ -z "$varhostname" ]]; then
	echo "The hostname can not be empty. Exiting ..."
	exit 1
fi

KEYFILE="gpg_keys/$varhostname.gpg"
if [[ -e "$KEYFILE" ]]; then
	echo
	echo "$KEYFILE already exists"
	echo "Key not created. Delete the existing and run again."
	exit 1
fi

echo
read -rp "What is your passphrase (warning this will print to screen) ? " varpassphrase
if [[ -z "$varpassphrase" ]]; then
	echo "The passphrase can not be empty. Exiting ..."
	exit 1
fi

GNUPGHOME="$(mktemp -d)"
export GNUPGHOME
cleanup() {
	gpgconf --kill gpg-agent || true
	rm -rf "$GNUPGHOME"
}
trap cleanup EXIT

if ! GPGOUTPUT="$(gpg --batch --generate-key 2>&1 <<EOF
Key-Type: RSA
Key-Length: 4096
Subkey-Type: RSA
Subkey-Length: 4096
Subkey-Usage: encrypt
Name-Real: $varhostname Backup
Name-Comment: Backup
Name-Email: backup@$varhostname
Expire-Date: 0
Passphrase: $varpassphrase
%commit
EOF
)"; then
	echo
	echo "Key generation failed:"
	echo "$GPGOUTPUT"
	exit 1
fi

FINGERPRINT="$(gpg --list-secret-keys --with-colons | awk -F: '/^fpr:/ && !seen++ { print $10 }')"

# Export to a temporary file first so that a failure does not leave a
# truncated key behind. The passphrase goes over stdin, so it is neither
# prompted for again nor visible in the process list.
gpg --batch --pinentry-mode loopback --passphrase-fd 0 \
	--export-secret-keys "$FINGERPRINT" > "$GNUPGHOME/export.gpg" <<< "$varpassphrase"
mv "$GNUPGHOME/export.gpg" "$KEYFILE"

cat <<EOF

Add these to the inventory host variables

gpg_passphrase=$varpassphrase gpg_keyid=$FINGERPRINT

EOF
