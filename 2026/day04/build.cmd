@echo off
REM build.cmd

setlocal

set SRC=aoc-2026-day4.intcodeS

if "%1"=="" goto buildit

set SRC=%1

:buildit

echo Building %SRC%
perl ..\..\intcode\compile.pl -m a.map %SRC% > a.intcode
