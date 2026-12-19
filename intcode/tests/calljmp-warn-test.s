@calljmp &a b
add *-1 *-1 dummy
b: 
hlt
a:
jf 0 ~0
@raw dummy:0
