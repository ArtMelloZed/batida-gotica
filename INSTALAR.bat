@echo off
chcp 65001 >nul
title Batida Gotica
if not exist "%~dp0atualizar.ps1" (
  echo Primeiro extraia o zip inteiro: botao direito, Extrair tudo. Depois rode de novo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0atualizar.ps1"
