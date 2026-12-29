# AetherEngine

Нативная Windows-графическая демонстрация на C++17 и Direct3D 11. Сборка
MinGW включает C++ runtime статически; сторонние DLL рядом с `.exe` не нужны.
В архив игры включена подписанная Microsoft библиотека `d3dcompiler_47.dll`,
чтобы запуск не зависел от её наличия в системной папке Windows.

## Сборка

Запустите `AetherEngine.bat` в Windows. Скрипт извлечёт встроенные исходники,
найдёт MSVC, MinGW-w64 или Clang и соберёт `AetherEngine.exe`.

Для ручной сборки с MinGW-w64:

```bat
g++.exe -std=c++17 -O2 -static -static-libgcc -static-libstdc++ -mwindows src\main.cpp -o AetherEngine.exe ^
  -ld3d11 -ldxgi -luser32 -lgdi32
```

В Windows 10/11 системные DLL Direct3D, включая `d3dcompiler_47.dll`,
уже входят в состав ОС; движок использует эту библиотеку для компиляции шейдеров.
