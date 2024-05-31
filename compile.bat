@echo off
c:
cd\hpro\dev\hprows
cls

echo COMPILANDO HPROWS
echo =================
if exist *.dcu del *.dcu
if exist hprows.exe del hprows.exe
call \hpro\dev\edulib\compilar_dpr hprows.dpr
signcode hprows.exe
echo:

echo COMPILANDO HPROWSAPP
echo ====================
if exist *.dcu del *.dcu
if exist hprowsapp.exe del hprowsapp.exe
call \hpro\dev\edulib\compilar_dpr hprowsapp.dpr
signcode hprowsapp.exe
echo:

echo COMPILANDO HPROWS64
echo ===================
if exist *.dcu del *.dcu
if exist hprows64.exe del hprows64.exe
call \hpro\dev\edulib\compilar_dpr64 hprows64.dpr
signcode hprows64.exe
echo:

echo COMPILANDO HPROWSAPP64
echo ======================
if exist *.dcu del *.dcu
if exist hprowsapp64.exe del hprowsapp64.exe
call \hpro\dev\edulib\compilar_dpr64 hprowsapp64.dpr
signcode hprowsapp64.exe

echo Copiando arquivos para rede
echo ===========================
copy *.exe f:\sistemas\edulib
copy *.exe c:\hpro\edulib