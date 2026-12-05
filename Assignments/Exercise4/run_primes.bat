@echo off
setlocal

echo Compiling...
iverilog -o primes_sim primes.v primes_tb.v
if errorlevel 1 (
  echo.
  echo COMPILE FAILED
  pause
  exit /b 1
)

echo.
echo Running simulation...
vvp primes_sim
if errorlevel 1 (
  echo.
  echo SIMULATION FAILED
  pause
  exit /b 1
)

echo.
echo Opening GTKWave (primes.vcd)
gtkwave primes.vcd

endlocal
