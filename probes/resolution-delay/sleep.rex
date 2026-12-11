/* How late SysSleep wakes: ten sleeps of 50 ms and ten of 10 ms. */
do ms over .array~of(50, 10)
  line = ms "ms:"
  do 10
    call time "R"; call SysSleep ms / 1000; line = line format(time("E"),,3)
  end
  say line
end
