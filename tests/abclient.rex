u = "ws://127.0.0.1:9312"
ws = .WebSocket~new(u"/getCaseCount"); n = ws~receive; ws~close; say n "cases"
do i = 1 to n
  ws = .WebSocket~new(u"/runCase?case="i"&agent=ooRexx"); ws~maxMessage = 67108864
  do forever
    m = .nil
    do
      m = ws~receive
    catch c = user WebSocketError
    end
    if m == .nil then leave
    if ws~binary then ws~sendBinary(m); else ws~send(m)
  end
end
ws = .WebSocket~new(u"/updateReports?agent=ooRexx"); m = ws~receive
::requires "websocket.cls"
