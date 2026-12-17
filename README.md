# Creación masiva de VLANs en VMware (PowerCLI + GUI)

![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue?logo=powershell&logoColor=white)
![VMware PowerCLI](https://img.shields.io/badge/VMware-PowerCLI-607078?logo=vmware&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Windows-lightgrey?logo=windows)
[![License](https://img.shields.io/badge/License-MIT-green)](LICENSE)

[![GitHub release](https://img.shields.io/github/v/release/jangelgon1/VMware-Tools?sort=semver)](https://github.com/jangelgon1/VMware-Tools/releases)
[![GitHub last commit](https://img.shields.io/github/last-commit/jangelgon1/VMware-Tools)](https://github.com/jangelgon1/VMware-Tools/commits/main)
[![GitHub issues](https://img.shields.io/github/issues/jangelgon1/VMware-Tools)](https://github.com/jangelgon1/VMware-Tools/issues)
[![GitHub stars](https://img.shields.io/github/stars/jangelgon1/VMware-Tools)](https://github.com/jangelgon1/VMware-Tools/stargazers)
[![Build & Release](https://github.com/jangelgon1/VMware-Tools/actions/workflows/release.yml/badge.svg)](https://github.com/jangelgon1/VMware-Tools/actions/workflows/release.yml)
[![Build Status](https://github.com/jangelgon1/VMware-Tools/actions/workflows/ci.yml/badge.svg)](https://github.com/jangelgon1/VMware-Tools/actions)

Script en PowerShell con interfaz gráfica (WinForms) para crear **grupos de puertos (VLANs) de forma masiva** en hosts ESXi gestionados por vCenter, tanto sobre **vSwitch estándar** como sobre **vSwitch distribuido (vDS)**.

## Características

- Autenticación interactiva contra vCenter.
- Selección dinámica de **clúster**, **vSwitch/vDS** y **hosts**.
- Soporte para **vSwitch estándar** y **vDS**.
- Parseo robusto del fichero `vlans.txt` con validación y detección de duplicados.
- **Modo simulación** para validar antes de ejecutar.
- **Prefijo opcional** para los nombres de los port groups.
- **Selección rápida de hosts**: Todos / Ninguno / Invertir.
- **Confirmación previa** con resumen de la operación.
- **Log persistente** a fichero y **exportación a CSV** de resultados.
- Manejo de errores independiente por host y por VLAN.

## Requisitos

- Windows con **PowerShell 5.1** (o PowerShell 7 en modo Windows PowerShell).
- Módulo **VMware.PowerCLI** instalado:

```powershell
Install-Module -Name VMware.PowerCLI -Scope CurrentUser -Force
