@echo off
REM build.cmd

setlocal

set SRC=aoc-2026-day5-jit.s

if "%1"=="" goto buildit

set SRC=%1

:buildit

echo Building %SRC%
perl ..\..\intcode\compile.pl %SRC%
