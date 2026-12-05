@echo off
setlocal
echo Compiling RGB Controller...
iverilog -o rgb_sim pwm.v rgb_controller.v rgb_controller_tb.v
if errorlevel 1 (
  echo.
  echo COMPILE FAILED
  pause
  exit /b 1
)
echo.
echo Running simulation...
vvp rgb_sim
if errorlevel 1 (
  echo.
  echo SIMULATION FAILED
  pause
  exit /b 1
)
echo.
echo Opening GTKWave (rgb_controller.vcd)
gtkwave rgb_controller.vcd
endlocal