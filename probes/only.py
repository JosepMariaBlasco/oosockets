# only.py <testGroup> <new file> <method>: the group with that test alone
import re,sys
s=open(sys.argv[1],newline='').read()
parts=re.split(r'(?mi)(?=^::(?:method|class|routine|requires|attribute|options|resource))',s)
open(sys.argv[2],'w',newline='').write(''.join(x for x in parts if not re.match(r'(?i)::method test_',x) or x.lower().startswith('::method '+sys.argv[3])))
