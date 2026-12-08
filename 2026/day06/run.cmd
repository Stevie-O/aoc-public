@echo off
REM run.cmd
setlocal

REM every time I hate Bash all I have to do is look at cmd.exe and it looks good by comparison
if not defined LPRUN (
   where /q lprun9 && set LPRUN=lprun9
)
if not defined LPRUN set LPRUN=lprun8
%LPRUN% -optimize ..\..\intcode\intcoderun.linq a.intcode %*
