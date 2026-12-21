/* urls.rex FILE: for each line, the host, the port and the target URL gives,
   or "-" if it refuses it; and whether the URL it writes gives the same. */
parse arg file
do s over .stream~new(file)~arrayIn
  do
    u = .URL~new(s)
    v = .URL~new(u~string)
    same = (u~host == v~host) & (u~port == v~port) & (u~string == v~string) & (u~user == v~user) & (u~password == v~password)
    say u~host || "09"x || u~port || "09"x || same
  catch syntax
    say "-"
  end
end
::requires "oosockets.cls"
