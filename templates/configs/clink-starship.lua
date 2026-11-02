-- Clink Starship integration for Windows CMD (%LOCALAPPDATA%\clink\starship.lua)
os.execute("chcp 65001 >nul")
load(io.popen('starship init cmd'):read("*a"))()
