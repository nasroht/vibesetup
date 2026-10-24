-- Clink Starship integration for Windows CMD (%LOCALAPPDATA%\clink\starship.lua)
load(io.popen('starship init cmd'):read("*a"))()
