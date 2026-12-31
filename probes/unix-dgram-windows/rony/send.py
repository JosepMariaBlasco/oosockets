import socket, sys
if not hasattr(socket, 'AF_UNIX'): sys.exit('Python %s here has no AF_UNIX' % sys.version.split()[0])
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.connect(sys.argv[1]); s.sendall(sys.argv[2].encode()); s.close()
