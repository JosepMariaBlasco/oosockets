/* pair.rex [rounds]: makes UnixSocket pairs and checks that both ends
   belong to this process and talk to each other (probes/windows-unix-peer,
   check 1). With attacker.rex running, an end may instead be connected to
   the attacker. */
parse arg rounds .
if rounds == "" then rounds = 1
me = SysQueryProcess("PID")
do r = 1 to rounds
  call onePair r, me
end
exit

onePair: procedure
  use arg r, me
  signal on syntax name failed
  pr = .UnixSocket~pair
  signal off syntax
  a = pr[1]; b = pr[2]
  say "pair" r": this process" me", a's peer" peer(a)", b's peer" peer(b)
  a~readTimeout = 3; b~readTimeout = 3
  call send b, "secret from b"
  call recv a, "a"
  call send a, "secret from a"
  call recv b, "b"
  a~close; b~close
  return
failed:
  say "pair" r": .UnixSocket~pair failed:" condition("O")~code condition("O")~message
  return

peer: procedure
  use arg s
  signal on syntax name nopeer
  return s~peerProcess
nopeer:
  return "("condition("O")~message")"

send: procedure
  use arg s, text
  signal on syntax name nosend
  s~lineOut(text)
  return
nosend:
  say "  send" text":" condition("O")~message
  return

recv: procedure
  use arg s, who
  signal on syntax name norecv
  line = s~lineIn
  say "  " who "got:" line
  return
norecv:
  say "  " who "got nothing:" condition("O")~message
  return
::requires "oosockets.cls"
