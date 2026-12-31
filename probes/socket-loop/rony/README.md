# SocketLoop: what Rony's side tried (31 December 2026, Linux x86_64)

The changes in `src/oosockets.cls` of this branch, on top of `socket-loop-probe`:

- `nextDue` asks for the time once: a rest just below 0 meant "wait for ever".
- `close(socket)`: closes when everything that `send` keeps has gone, without stopping the loop. The
  loop uses it itself at the end of a connection.
- A handler with a method `errorRaised` gets a SYNTAX condition of its messages (socket, loop,
  condition), and the loop goes on. Without it, the condition comes out of `run`. A server socket
  whose message failed is left alone for a second (too many open files: it stays ready).

| Program | Shows |
|---|---|
| `timers.rex 5` | five timers and no socket: `run` must return |
| `errors.rex no`, `errors.rex wants` | a handler that divides by zero, without and with `errorRaised` |
| `many.rex`, started with `ulimit -n 40`, and 60 connections to the port in `port.txt` | too many open files |
| `serve.rex send` or `sendClose` (or with `tls` too), then `clients.py half`, `close`, `resets`, `good`, or `lazy.py lazy`, `lazyhalf` | long answers: clients that close their sending side, leave with a reset, or take nothing |

For TLS, `serve.rex` wants `server.pem`, and `clients.py` `server-cert.pem`, as `Certificate~selfSigned` makes them.
