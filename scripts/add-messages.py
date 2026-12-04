#!/usr/bin/env python3
"""Add ooSockets' messages to a copy of ooRexx's rexxmsg.xml and regenerate.

    add-messages.py MESSAGES_DIR OUT_DIR

MESSAGES_DIR is main/trunk/interpreter/messages of some revision (with its
.xsl files) and OUT_DIR gets interpreter/messages/ and api/ with rexxmsg.xml
and the files Xalan generates from it, at their places in main/trunk. The
SubMessages come from integration/messages/new-messages.xml; each goes into
its Message, in subcode order. Stops if a subcode, MessageNumber or symbolic
name is taken already. Needs Xalan (Xalan-C).
"""
import os, re, shutil, subprocess, sys

here = os.path.dirname(os.path.abspath(__file__))
new = os.path.join(here, "..", "integration", "messages", "new-messages.xml")
src, out = sys.argv[1], sys.argv[2]

text = open(os.path.join(src, "rexxmsg.xml"), encoding="utf-8").read()
blocks = re.findall(r"( *<SubMessage>.*?</SubMessage>\n)", open(new, encoding="utf-8").read(), re.S)
field = lambda b, t: re.search(rf"<{t}>(.*?)</{t}>", b, re.S).group(1)

for b in blocks:
    code, sub, num, name = (field(b, t) for t in ("Code", "Subcode", "MessageNumber", "SymbolicName"))
    if re.search(rf"<MessageNumber>{num}</MessageNumber>", text):
        sys.exit(f"MessageNumber {num} is taken already")
    if re.search(rf"<SymbolicName>{name}</SymbolicName>", text):
        sys.exit(f"{name} exists already")
    m = re.search(rf"<Message>\s*<Code>{code}</Code>.*?</Message>", text, re.S)
    msg = m.group(0)
    subs = list(re.finditer(r" *<SubMessage>.*?</SubMessage>\n", msg, re.S))
    if any(field(s.group(0), "Subcode") == sub for s in subs):
        sys.exit(f"{code}.{sub} is taken already")
    later = [s for s in subs if int(field(s.group(0), "Subcode")) > int(sub)]
    at = later[0].start() if later else msg.index("    </Subcodes>")
    text = text[:m.start()] + msg[:at] + b + msg[at:] + text[m.end():]

msgs = os.path.join(out, "interpreter", "messages"); api = os.path.join(out, "api")
os.makedirs(msgs, exist_ok=True); os.makedirs(api, exist_ok=True)
open(os.path.join(msgs, "rexxmsg.xml"), "w", encoding="utf-8", newline="").write(text)
xml = os.path.join(msgs, "rexxmsg.xml")
for target, xsl in [("RexxErrorCodes.h", "RexxErrorCodes.xsl"), ("RexxMessageNumbers.h", "RexxMessageNumbers.xsl"),
                    ("RexxMessageTable.h", "RexxMessageTable.xsl"), ("RexxErrorMessages.h", "RexxErrorMessages.xsl"),
                    ("errnums.xml", "errnums.xsl")]:
    subprocess.run(["Xalan", "-o", os.path.join(msgs, target), xml, os.path.join(src, xsl)], check=True)
subprocess.run(["Xalan", "-o", os.path.join(api, "oorexxerrors.h"), xml, os.path.join(src, "ApiErrorCodes.xsl")], check=True)
for f in ("errnumsrxqueue", "errnumssubcom", "errnumsrexxc"):
    subprocess.run(["Xalan", "-o", os.path.join(out, f + ".check"), xml, os.path.join(src, f + ".xsl")], check=True)
    same = open(os.path.join(out, f + ".check"), "rb").read() == open(os.path.join(src, f + ".xml"), "rb").read()
    os.remove(os.path.join(out, f + ".check"))
    if not same:
        sys.exit(f"{f}.xml would change too: look at it")
print(f"{len(blocks)} messages added; the files are in {out}")
