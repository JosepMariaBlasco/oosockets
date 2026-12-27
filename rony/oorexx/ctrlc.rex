/* ctrlc.rex what: a loop for a Ctrl-C (SIGINT) from outside; says what CATCH got */
parse arg what
a = .DateTime~new; b = a - a; say "ready"; .output~flush
do
  do i = 1 to 100000000
    select case what
      when "DateTime" then x = .DateTime~new
      when "Difference" then x = (.DateTime~new - a)~totalSeconds
      when "File" then x = .File~new("/tmp/x")~name
      when "Set" then x = .set~of(1, 2, 3)~union(.set~of(3, 4))
      when "Properties" then do; x = .Properties~new; x~setProperty("a", "b"); y = x~getProperty("a"); end
      when "Stream" then do; x = .Stream~new("ctrlc.txt"); do y over x; end; x~close; end
      when "own method" then x = .M~sub(i)
      otherwise x = i~d2x
    end
  end
catch halt; say "HALT"
catch c = syntax; say c~code c~message; do x over c~traceback; say "   " x~strip; end
end
::class M
::method sub class
  use arg n
  y = n + 1; y = y~d2x; return y
