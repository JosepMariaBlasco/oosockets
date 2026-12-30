do i = 1 to 3
  do
    call ("uses"i".rex")
  catch c = syntax
    say "uses"i".rex:" c~code c~message
  end
end
