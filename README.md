# AetherEngine

Нативная Windows-графическая демонстрация на C++17 и Direct3D 11.

## Сборка

Запустите `AetherEngine.bat` в Windows. Скрипт извлечёт встроенные исходники,
найдёт MSVC, MinGW-w64 или Clang и соберёт `AetherEngine.exe`.

Для ручной сборки с MinGW-w64:

```bat
g++.exe -std=c++17 -O2 -mwindows src\main.cpp -o AetherEngine.exe ^
  -ld3d11 -ldxgi -luser32 -lgdi32
```
