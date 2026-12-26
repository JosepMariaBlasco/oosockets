# both.sh BUILD: the UDP and DTLS groups, with main's tests and with the new ones
o=/tmp/both.log
show() { grep -E "elsewhere|left out|Tests ran|Failures:|Errors:|^ +Test:|Message:|Socket error" $o | cut -c1-400; }
cp -R tests /tmp/tests.new
cp probes/jenkins-tests/old/* tests/
echo "######## OLD tests"; scripts/test.sh "$1" UDPSocket DTLSSocket > $o 2>&1 < /dev/null; show
cp /tmp/tests.new/peer.cls /tmp/tests.new/UDPSocket.testGroup /tmp/tests.new/DTLSSocket.testGroup tests/
echo "######## NEW tests"; scripts/test.sh "$1" UDPSocket DTLSSocket UnixDatagramSocket > $o 2>&1 < /dev/null; show
