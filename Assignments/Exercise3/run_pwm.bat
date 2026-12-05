@echo off
echo Compiling PWM Generator...
iverilog -g2005 -Wall -o pwm_sim PWM_Gen.v PWM_Gen_tb.v

if errorlevel 1 (
    echo.
    echo COMPILE FAILED
    pause
    exit /b
)

echo.
echo Running Simulation
vvp pwm_sim

echo.
echo Opening GTKWave
gtkwave dump.vcd

pause
