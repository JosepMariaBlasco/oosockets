# Solaris' ping: its exit code for an answer, silence, and "time exceeded"
uname -a; ls -lL /usr/sbin/ping
t() { echo "--- $*"; "$@"; echo "exit $?"; }
t /usr/sbin/ping -n 127.0.0.1 10
t /usr/sbin/ping -n -A inet6 ::1 10
t /usr/sbin/ping -n 1.1.1.1 4
t /usr/sbin/ping -n -t 1 1.1.1.1 4
t /usr/sbin/ping -n -v -t 1 1.1.1.1 4
t /usr/sbin/ping -n -s -v -t 1 1.1.1.1 56 2
t /usr/sbin/ping -n 203.0.113.1 4
t /usr/sbin/ping -n 240.0.0.1 4
exit 0
