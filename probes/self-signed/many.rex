/* many.rex n dir key: n certificates by selfSigned, each read back by TLSOptions */
parse arg n dir key .
call time "r"
do i = 1 to n
  f = dir"/c"i".pem"
  .Certificate~selfSigned(f, "localhost", , key)
  .TLSOptions~new~certificate(f)
end
say n key "in" time("e") "s"
::requires "oosockets.cls"
