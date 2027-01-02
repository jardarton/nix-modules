# The desktop of one agent screen: dark terminal colors, a plain background and the bar.
xrdb -nocpp -merge @out@/share/agent-screens/Xresources
xsetroot -solid '#1b1a1e'
exec tint2 -c @out@/share/agent-screens/tint2rc
