ws = .WebSocket~new("ws://127.0.0.1:9313/")
do t over .array~of("", "ñ€😀"~copies(1000), "x"~copies(3000000)); ws~send(t); if ws~receive \== t then say "WRONG"; end
ws~sendBinary("00FF"x~copies(50000)); if ws~receive \== "00FF"x~copies(50000) then say "WRONG"
call time "R"; do 3000; ws~send("hello"); x = ws~receive; end; say "3000 round trips" trunc(3000 / time("E")) "/s"
say ws~close(1000, "adiós") ws~closeCode
::requires "websocket.cls"
