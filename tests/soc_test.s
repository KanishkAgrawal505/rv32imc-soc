.option norelax
  lui  s0, 0x40010      # GPIO base
  lui  s1, 0x20000      # data RAM base
  c.li a0, -20
  c.li a1, 3
  div  a2, a0, a1       # -6
  rem  a3, a0, a1       # -2
  c.add a2, a3          # -8
  sw   a2, 0(s1)        # straddles words after compressed code
  c.li a4, 0
  c.li a5, 5
loop:
  c.add a4, a5
  c.addi a5, -1
  c.bnez a5, loop       # a4 = 15
  jal  ra, sub8
  lw   t0, 0(s1)
  add  a4, a4, t0       # 15 + (-8) = 7
  c.addi a4, 8          # 15
  sw   a4, 0(s0)        # LEDs
done:
  c.j  done
sub8:
  addi a4, a4, 0
  c.addi a4, 8
  c.addi a4, -8
  c.jr ra
