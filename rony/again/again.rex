/* the package's first lines end in an error: what does the second load do? */
do i = 1 to 3
  do
    p = .context~package~loadPackage("refuses.cls")
    say "load" i": loaded, classes:" p~classes~items
  catch c = syntax
    say "load" i":" c~code c~message
  end
end
