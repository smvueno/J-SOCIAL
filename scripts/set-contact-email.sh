#!/usr/bin/env bash
# Put the commercial-licence contact address on the web page and in the README.
# The address comes from the environment so it is never written into a script.
# Usage: JSOCIAL_CONTACT_EMAIL=<address> ./scripts/set-contact-email.sh
set -euo pipefail
cd "$(dirname "$0")/.."

: "${JSOCIAL_CONTACT_EMAIL:?set JSOCIAL_CONTACT_EMAIL to the contact address}"

python3 - <<'EOF'
import os, re
email = os.environ["JSOCIAL_CONTACT_EMAIL"]
link = "mailto:%s?subject=J-SOCIAL%%20commercial%%20licence" % email
user, domain = email.split("@")
spoken = "%s at %s" % (user, domain.replace(".", " dot "))

# On the web page the address is never written out: a script in the page builds the mailto link
# from data-mail, so address-harvesting bots find nothing. Without scripts the button reads "Email <spoken>".
path = "site/index.html"
text = open(path).read()
text, count = re.subn(
    r'<a class="btn ghost" href="[^"]*"(?: data-mail="[^"]*" data-mail-label="[^"]*")?>(Ask for a commercial licence|Email [^<]*)</a>',
    '<a class="btn ghost" href="#commercial" data-mail="%s|%s|J-SOCIAL commercial licence" data-mail-label="Email {email}">Email %s</a>' % (user, domain, spoken),
    text,
)
assert count == 1, "commercial licence button not found in site/index.html"
open(path, "w").write(text)

path = "README.md"
text = open(path).read()
text, count = re.subn(
    r'^(\[Open an issue\]\(.*Commercial licence.*|Email \[.*\]\(mailto:.*)$',
    "Email [%s](%s) with what you have in mind." % (email, link),
    text,
    flags=re.M,
)
assert count == 1, "commercial licence line not found in README.md"
open(path, "w").write(text)
EOF

echo "Contact address set in site/index.html and README.md."
