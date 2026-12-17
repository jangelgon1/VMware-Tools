<#
.SYNOPSIS
    Creación masiva de VLANs (port groups) en hosts ESXi gestionados por vCenter.

.DESCRIPTION
    Interfaz gráfica para crear grupos de puertos (VLANs) de forma masiva
    en vSwitch estándar o Distributed Switch (vDS).

.AUTHOR
    Jose Angel / Versia Sistemas TI

.COPYRIGHT
    Copyright (c) 2026 Jose Angel / Versia Sistemas TI
    Todos los derechos reservados.

.LICENSE
    MIT License. Ver fichero LICENSE para más detalles.

.VERSION
    1.0.0

.NOTES
    Requiere PowerShell 5.1+ y el módulo VMware.PowerCLI.
#>

# ========== Ajuste de política de ejecución solo para este proceso ==========
try {
    Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force -ErrorAction Stop
} catch {
    # Si no se puede cambiar (por GPO), continuamos; podría fallar más adelante
}

# ========== Cargar ensamblados para GUI ==========
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

# ========== Comprobación de VMware.PowerCLI ==========
function Test-PowerCLI {
    try {
        $mod = Get-Module -ListAvailable -Name VMware.PowerCLI -ErrorAction SilentlyContinue
        if (-not $mod) { return $false }
        return $true
    } catch {
        return $false
    }
}

if (-not (Test-PowerCLI)) {
    $msg = @(
        "No se ha detectado el módulo VMware.PowerCLI."
        ""
        "Instálelo ejecutando en una consola de PowerShell con permisos de administrador:"
        ""
        "    Install-Module -Name VMware.PowerCLI -Scope AllUsers -Force"
        ""
        "Si el equipo no tiene acceso a la Galería de PowerShell, descargue el módulo"
        "desde https://code.vmware.com/web/tool/12.0/vmware-powercli y descomprímalo"
        "en la carpeta de módulos de PowerShell."
        ""
        "La aplicación no puede continuar sin este requisito."
    ) -join "`r`n"

    [System.Windows.Forms.MessageBox]::Show($msg, "Falta VMware.PowerCLI", "OK", "Error")
    exit
}

# ========== Ruta del fichero COPYRIGHT.txt ==========
function Get-CopyrightFile {
    $baseDir = $null
    if ($MyInvocation.MyCommand.Path) {
        $baseDir = Split-Path -Parent $MyInvocation.MyCommand.Path
    } elseif ($PSScriptRoot) {
        $baseDir = $PSScriptRoot
    } else {
        try {
            $baseDir = Split-Path -Parent ([System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName)
        } catch {
            $baseDir = (Get-Location).Path
        }
    }
    if ($baseDir) {
        $candidate = Join-Path $baseDir "COPYRIGHT.txt"
        if (Test-Path $candidate) { return $candidate }
    }
    return $null
}

function Get-CopyrightText {
    $path = Get-CopyrightFile
    if ($path) {
        try {
            return (Get-Content -Path $path -Raw -Encoding UTF8)
        } catch {
            # Si falla la lectura, continuar con el texto por defecto
        }
    }
    return @(
        "CreateVlansGUI - Creación masiva de VLANs en VMware"
        ""
        "Versión: 1.0.0"
        "Copyright (c) 2026 Jose Angel / Versia Sistemas TI"
        "Licencia: MIT"
        "PowerShell 5.1+ / VMware PowerCLI"
    ) -join "`r`n"
}

# ============================================================
# Utilidades comunes
# ============================================================
function Get-Timestamp { (Get-Date).ToString("yyyyMMdd_HHmmss") }

function Parse-VlansFile {
    param([string]$Path)

    $validas    = @()
    $ignoradas  = @()
    $duplicadas = @()
    $vistosNombre = @{}
    $vistosVlan   = @{}

    $i = 0
    foreach ($raw in (Get-Content $Path)) {
        $i++
        $line = $raw.Trim()
        if ($line -eq "") { continue }

        $clean = $line -replace '^-\s*', ''
        $parts = $clean -split '\s*-\s*'
        if ($parts.Count -lt 5) {
            $ignoradas += "Línea ${i}: formato inesperado"
            continue
        }

        $nombre   = $parts[1].Trim()
        $vlanCamp = $parts[4].Trim()

        if ($nombre -match '^\d+\.\d+\.\d+\.\d+') {
            $ignoradas += "Línea ${i}: nombre parece IP ($nombre)"
            continue
        }
        if ($vlanCamp -notmatch 'VLAN_ID_(\d+)') {
            $ignoradas += "Línea ${i}: no contiene VLAN_ID"
            continue
        }
        $vlanId = [int]$Matches[1]
        if ($vlanId -lt 1 -or $vlanId -gt 4094) {
            $ignoradas += "Línea ${i}: VLAN ID $vlanId fuera de rango"
            continue
        }

        if ($vistosNombre.ContainsKey($nombre.ToLower())) {
            $duplicadas += "Línea ${i}: nombre duplicado '$nombre' (se conserva el primero)"
            continue
        }
        if ($vistosVlan.ContainsKey($vlanId)) {
            $duplicadas += "Línea ${i}: VLAN ID duplicado $vlanId (se conserva el primero)"
            continue
        }

        $vistosNombre[$nombre.ToLower()] = $true
        $vistosVlan[$vlanId] = $true

        $validas += [PSCustomObject]@{
            Nombre = $nombre
            VlanId = $vlanId
        }
    }

    $validas = $validas | Sort-Object Nombre
    return [PSCustomObject]@{
        Validas    = $validas
        Ignoradas  = $ignoradas
        Duplicadas = $duplicadas
    }
}

# ============================================================
# FASE 1: Autenticación en vCenter
# ============================================================
function Show-LoginForm {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Conexión a vCenter"
    $form.Size = New-Object System.Drawing.Size(470, 270)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false

    $lblServer = New-Object System.Windows.Forms.Label
    $lblServer.Text = "Servidor vCenter:"; $lblServer.Location = New-Object System.Drawing.Point(15, 25); $lblServer.Size = New-Object System.Drawing.Size(130, 20)
    $form.Controls.Add($lblServer)

    $txtServer = New-Object System.Windows.Forms.TextBox
    $txtServer.Location = New-Object System.Drawing.Point(160, 25); $txtServer.Size = New-Object System.Drawing.Size(280, 20)
    $form.Controls.Add($txtServer)

    $lblUser = New-Object System.Windows.Forms.Label
    $lblUser.Text = "Usuario:"; $lblUser.Location = New-Object System.Drawing.Point(15, 65); $lblUser.Size = New-Object System.Drawing.Size(130, 20)
    $form.Controls.Add($lblUser)

    $txtUser = New-Object System.Windows.Forms.TextBox
    $txtUser.Location = New-Object System.Drawing.Point(160, 65); $txtUser.Size = New-Object System.Drawing.Size(280, 20); $txtUser.Text = "administrator@vsphere.local"
    $form.Controls.Add($txtUser)

    $lblPass = New-Object System.Windows.Forms.Label
    $lblPass.Text = "Contraseña:"; $lblPass.Location = New-Object System.Drawing.Point(15, 105); $lblPass.Size = New-Object System.Drawing.Size(130, 20)
    $form.Controls.Add($lblPass)

    $txtPass = New-Object System.Windows.Forms.TextBox
    $txtPass.Location = New-Object System.Drawing.Point(160, 105); $txtPass.Size = New-Object System.Drawing.Size(280, 20); $txtPass.PasswordChar = "*"
    $form.Controls.Add($txtPass)

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Text = ""; $lblStatus.Location = New-Object System.Drawing.Point(15, 145); $lblStatus.Size = New-Object System.Drawing.Size(430, 20); $lblStatus.ForeColor = [System.Drawing.Color]::Red
    $form.Controls.Add($lblStatus)

    $btnConnect = New-Object System.Windows.Forms.Button
    $btnConnect.Text = "Conectar"; $btnConnect.Location = New-Object System.Drawing.Point(160, 185); $btnConnect.Size = New-Object System.Drawing.Size(130, 30)
    $form.Controls.Add($btnConnect)

    $btnCancel = New-Object System.Windows.Forms.Button
    $btnCancel.Text = "Cancelar"; $btnCancel.Location = New-Object System.Drawing.Point(305, 185); $btnCancel.Size = New-Object System.Drawing.Size(130, 30)
    $btnCancel.Add_Click({ $form.Close() })
    $form.Controls.Add($btnCancel)

    $script:Connected = $false
    $btnConnect.Add_Click({
        if ([string]::IsNullOrWhiteSpace($txtServer.Text) -or [string]::IsNullOrWhiteSpace($txtUser.Text) -or [string]::IsNullOrWhiteSpace($txtPass.Text)) {
            $lblStatus.Text = "Debe rellenar todos los campos."; return
        }
        $lblStatus.ForeColor = [System.Drawing.Color]::Blue; $lblStatus.Text = "Conectando con vCenter..."; $form.Refresh()
        try {
            Connect-VIServer -Server $txtServer.Text.Trim() -User $txtUser.Text.Trim() -Password $txtPass.Text -ErrorAction Stop | Out-Null
            $script:Connected = $true
            $form.Close()
        } catch {
            $lblStatus.ForeColor = [System.Drawing.Color]::Red; $lblStatus.Text = "Error: $($_.Exception.Message)"
        }
    })

    [void]$form.ShowDialog()
    return $script:Connected
}

# ============================================================
# FASE 2: Ventana principal
# ============================================================
function Show-MainForm {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Creación masiva de VLANs en ESXi / vDS"
    $form.Size = New-Object System.Drawing.Size(760, 700)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false

    # ---------------- Archivo VLANs ----------------
    $lblVlans = New-Object System.Windows.Forms.Label
    $lblVlans.Text = "Archivo de VLANs:"; $lblVlans.Location = New-Object System.Drawing.Point(15, 25); $lblVlans.Size = New-Object System.Drawing.Size(150, 20)
    $form.Controls.Add($lblVlans)

    $txtVlans = New-Object System.Windows.Forms.TextBox
    $txtVlans.Location = New-Object System.Drawing.Point(170, 25); $txtVlans.Size = New-Object System.Drawing.Size(470, 20)
    $form.Controls.Add($txtVlans)

    $btnVlans = New-Object System.Windows.Forms.Button
    $btnVlans.Text = "Examinar..."; $btnVlans.Location = New-Object System.Drawing.Point(650, 24); $btnVlans.Size = New-Object System.Drawing.Size(80, 22)
    $form.Controls.Add($btnVlans)

    # ---------------- Clúster ----------------
    $lblCluster = New-Object System.Windows.Forms.Label
    $lblCluster.Text = "Clúster:"; $lblCluster.Location = New-Object System.Drawing.Point(15, 65); $lblCluster.Size = New-Object System.Drawing.Size(150, 20)
    $form.Controls.Add($lblCluster)

    $cmbCluster = New-Object System.Windows.Forms.ComboBox
    $cmbCluster.Location = New-Object System.Drawing.Point(170, 65); $cmbCluster.Size = New-Object System.Drawing.Size(470, 22); $cmbCluster.DropDownStyle = "DropDownList"
    foreach ($c in (Get-Cluster | Sort-Object Name)) { [void]$cmbCluster.Items.Add($c.Name) }
    $form.Controls.Add($cmbCluster)

    # ---------------- vDS / vSwitch ----------------
    $chkDistributed = New-Object System.Windows.Forms.CheckBox
    $chkDistributed.Text = "Usar Distributed Switch (vDS)"
    $chkDistributed.Location = New-Object System.Drawing.Point(15, 100); $chkDistributed.Size = New-Object System.Drawing.Size(250, 20)
    $form.Controls.Add($chkDistributed)

    $lblVSwitch = New-Object System.Windows.Forms.Label
    $lblVSwitch.Text = "vSwitch / vDS:"; $lblVSwitch.Location = New-Object System.Drawing.Point(15, 130); $lblVSwitch.Size = New-Object System.Drawing.Size(150, 20)
    $form.Controls.Add($lblVSwitch)

    $cmbVSwitch = New-Object System.Windows.Forms.ComboBox
    $cmbVSwitch.Location = New-Object System.Drawing.Point(170, 130); $cmbVSwitch.Size = New-Object System.Drawing.Size(470, 22); $cmbVSwitch.DropDownStyle = "DropDownList"
    $form.Controls.Add($cmbVSwitch)

    # ---------------- Prefijo ----------------
    $lblPrefijo = New-Object System.Windows.Forms.Label
    $lblPrefijo.Text = "Prefijo nombre PG:"; $lblPrefijo.Location = New-Object System.Drawing.Point(15, 165); $lblPrefijo.Size = New-Object System.Drawing.Size(150, 20)
    $form.Controls.Add($lblPrefijo)

    $txtPrefijo = New-Object System.Windows.Forms.TextBox
    $txtPrefijo.Location = New-Object System.Drawing.Point(170, 165); $txtPrefijo.Size = New-Object System.Drawing.Size(200, 20)
    $form.Controls.Add($txtPrefijo)

    $chkSimular = New-Object System.Windows.Forms.CheckBox
    $chkSimular.Text = "Simulación (no crear)"
    $chkSimular.Location = New-Object System.Drawing.Point(400, 165); $chkSimular.Size = New-Object System.Drawing.Size(200, 20)
    $form.Controls.Add($chkSimular)

    # ---------------- Hosts ----------------
    $lblHosts = New-Object System.Windows.Forms.Label
    $lblHosts.Text = "Hosts:"; $lblHosts.Location = New-Object System.Drawing.Point(15, 205); $lblHosts.Size = New-Object System.Drawing.Size(150, 20)
    $form.Controls.Add($lblHosts)

    $btnTodos = New-Object System.Windows.Forms.Button
    $btnTodos.Text = "Todos"; $btnTodos.Location = New-Object System.Drawing.Point(170, 200); $btnTodos.Size = New-Object System.Drawing.Size(70, 22)
    $form.Controls.Add($btnTodos)

    $btnNinguno = New-Object System.Windows.Forms.Button
    $btnNinguno.Text = "Ninguno"; $btnNinguno.Location = New-Object System.Drawing.Point(245, 200); $btnNinguno.Size = New-Object System.Drawing.Size(70, 22)
    $form.Controls.Add($btnNinguno)

    $btnInvertir = New-Object System.Windows.Forms.Button
    $btnInvertir.Text = "Invertir"; $btnInvertir.Location = New-Object System.Drawing.Point(320, 200); $btnInvertir.Size = New-Object System.Drawing.Size(70, 22)
    $form.Controls.Add($btnInvertir)

    $lstHosts = New-Object System.Windows.Forms.ListBox
    $lstHosts.Location = New-Object System.Drawing.Point(170, 230); $lstHosts.Size = New-Object System.Drawing.Size(470, 150); $lstHosts.SelectionMode = "MultiExtended"
    $form.Controls.Add($lstHosts)

    # ---------------- Estado ----------------
    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Text = ""; $lblStatus.Location = New-Object System.Drawing.Point(15, 395); $lblStatus.Size = New-Object System.Drawing.Size(720, 20)
    $lblStatus.ForeColor = [System.Drawing.Color]::Blue
    $form.Controls.Add($lblStatus)

    # ---------------- Log ----------------
    $txtLog = New-Object System.Windows.Forms.TextBox
    $txtLog.Location = New-Object System.Drawing.Point(15, 420); $txtLog.Size = New-Object System.Drawing.Size(720, 180)
    $txtLog.Multiline = $true; $txtLog.ScrollBars = "Vertical"; $txtLog.ReadOnly = $true
    $form.Controls.Add($txtLog)

    # ---------------- Botones ----------------
    $btnExecute = New-Object System.Windows.Forms.Button
    $btnExecute.Text = "Ejecutar"; $btnExecute.Location = New-Object System.Drawing.Point(250, 615); $btnExecute.Size = New-Object System.Drawing.Size(120, 30)
    $form.Controls.Add($btnExecute)

    $btnCancel = New-Object System.Windows.Forms.Button
    $btnCancel.Text = "Cerrar"; $btnCancel.Location = New-Object System.Drawing.Point(390, 615); $btnCancel.Size = New-Object System.Drawing.Size(120, 30)
    $btnCancel.Add_Click({ $form.Close() })
    $form.Controls.Add($btnCancel)

    $btnAbout = New-Object System.Windows.Forms.Button
    $btnAbout.Text = "Acerca de"
    $btnAbout.Location = New-Object System.Drawing.Point(530, 615)
    $btnAbout.Size = New-Object System.Drawing.Size(100, 30)
    $btnAbout.Add_Click({
        $about = Get-CopyrightText
        [System.Windows.Forms.MessageBox]::Show($about, "Acerca de", "OK", "Information")
    })
    $form.Controls.Add($btnAbout)

    # ---------------- Variables de estado ----------------
    $script:LogPath = Join-Path $env:TEMP ("vlans_{0}.log" -f (Get-Timestamp))

    function Write-Log {
        param([string]$Texto, [string]$Color = "")
        $linea = "[{0}] {1}" -f (Get-Date).ToString("HH:mm:ss"), $Texto
        $txtLog.AppendText($linea + "`r`n")
        Add-Content -Path $script:LogPath -Value $linea -Encoding UTF8
        $txtLog.SelectionStart = $txtLog.Text.Length
        $txtLog.ScrollToCaret()
    }

    function Refresh-Switches {
        $cmbVSwitch.Items.Clear()
        $lstHosts.Items.Clear()
        $clusterName = $cmbCluster.SelectedItem
        if (-not $clusterName) { return }

        $clusterHosts = Get-Cluster -Name $clusterName | Get-VMHost | Sort-Object Name
        foreach ($h in $clusterHosts) { [void]$lstHosts.Items.Add($h.Name) }

        if ($chkDistributed.Checked) {
            $vdsList = Get-VDSwitch | Where-Object {
                $vdsHosts = $_.ExtensionData.Host | ForEach-Object { $_.Config.Host.Name }
                ($clusterHosts.Name | Where-Object { $vdsHosts -contains $_ }).Count -gt 0
            } | Sort-Object Name
            foreach ($vds in $vdsList) { [void]$cmbVSwitch.Items.Add($vds.Name) }
        } else {
            $vsws = $clusterHosts | Get-VirtualSwitch | Select-Object -ExpandProperty Name -Unique | Sort-Object
            foreach ($v in $vsws) { [void]$cmbVSwitch.Items.Add($v) }
        }
        if ($cmbVSwitch.Items.Count -gt 0) { $cmbVSwitch.SelectedIndex = 0 }
    }

    $cmbCluster.Add_SelectedIndexChanged({ Refresh-Switches })
    $chkDistributed.Add_CheckedChanged({ Refresh-Switches })

    $btnTodos.Add_Click({
        for ($i = 0; $i -lt $lstHosts.Items.Count; $i++) { $lstHosts.SetSelected($i, $true) }
    })
    $btnNinguno.Add_Click({ $lstHosts.ClearSelected() })
    $btnInvertir.Add_Click({
        for ($i = 0; $i -lt $lstHosts.Items.Count; $i++) {
            $lstHosts.SetSelected($i, -not $lstHosts.GetSelected($i))
        }
    })

    $btnVlans.Add_Click({
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Filter = "Archivos de texto (*.txt)|*.txt|Todos (*.*)|*.*"
        if ($dlg.ShowDialog() -eq "OK") {
            $txtVlans.Text = $dlg.FileName
            $res = Parse-VlansFile -Path $dlg.FileName
            $txtLog.Clear()
            Write-Log "Archivo cargado: $($dlg.FileName)"
            Write-Log "VLANs válidas: $($res.Validas.Count)"
            if ($res.Ignoradas.Count -gt 0) {
                Write-Log "Líneas ignoradas: $($res.Ignoradas.Count)"
                foreach ($ig in $res.Ignoradas) { Write-Log "  - $ig" }
            }
            if ($res.Duplicadas.Count -gt 0) {
                Write-Log "Duplicados detectados: $($res.Duplicadas.Count)"
                foreach ($dup in $res.Duplicadas) { Write-Log "  - $dup" }
            }
            $lblStatus.ForeColor = [System.Drawing.Color]::Blue
            $lblStatus.Text = "Archivo cargado: $($res.Validas.Count) VLANs válidas."
        }
    })

    $btnExecute.Add_Click({
        if ([string]::IsNullOrWhiteSpace($txtVlans.Text) -or -not (Test-Path $txtVlans.Text)) {
            [System.Windows.Forms.MessageBox]::Show("Debe seleccionar un archivo de VLANs válido.", "Aviso", "OK", "Warning"); return
        }
        if (-not $cmbCluster.SelectedItem) {
            [System.Windows.Forms.MessageBox]::Show("Debe seleccionar un clúster.", "Aviso", "OK", "Warning"); return
        }
        if (-not $cmbVSwitch.SelectedItem) {
            [System.Windows.Forms.MessageBox]::Show("Debe seleccionar un vSwitch / vDS.", "Aviso", "OK", "Warning"); return
        }

        $esDistribuido = $chkDistributed.Checked
        $simular       = $chkSimular.Checked
        $prefijo       = $txtPrefijo.Text.Trim()

        $selectedHosts = @($lstHosts.SelectedItems | ForEach-Object { $_.ToString() } | Sort-Object)
        if (-not $esDistribuido -and $selectedHosts.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show("Debe seleccionar al menos un host para vSwitch estándar.", "Aviso", "OK", "Warning"); return
        }

        $vlans = Parse-VlansFile -Path $txtVlans.Text
        if ($vlans.Validas.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show("No se encontraron VLANs válidas en el archivo.", "Aviso", "OK", "Warning"); return
        }

        $switchName = $cmbVSwitch.SelectedItem.ToString()
        $clusterName = $cmbCluster.SelectedItem.ToString()

        $msg = @()
        $msg += "Resumen de la operación:"
        $msg += "  Clúster        : $clusterName"
        $msg += "  Switch / vDS   : $switchName ($(if ($esDistribuido) {'Distribuido'} else {'Estándar'}))"
        $msg += "  VLANs a crear  : $($vlans.Validas.Count)"
        $msg += "  Hosts afectados: $(if ($esDistribuido) {'(vDS a nivel de vCenter)'} else {$selectedHosts.Count})"
        if ($prefijo) { $msg += "  Prefijo        : $prefijo" }
        if ($simular) { $msg += "  MODO SIMULACIÓN (no se crea nada)" }
        $msg += ""
        $msg += "¿Desea continuar?"
        $resp = [System.Windows.Forms.MessageBox]::Show(($msg -join "`r`n"), "Confirmar", "YesNo", "Question")
        if ($resp -ne "Yes") { return }

        $btnExecute.Enabled = $false
        $txtLog.Clear()
        $lblStatus.ForeColor = [System.Drawing.Color]::Blue
        $lblStatus.Text = if ($simular) { "Simulando..." } else { "Procesando..." }
        $form.Refresh()

        $creados = 0; $omitidos = 0; $errores = 0
        $resultados = New-Object System.Collections.ArrayList

        try {
            Write-Log "=== Inicio de operación ==="
            Write-Log "Clúster: $clusterName | Switch: $switchName | Tipo: $(if ($esDistribuido){'vDS'}else{'Estándar'})"
            Write-Log "VLANs: $($vlans.Validas.Count) | Hosts: $($selectedHosts.Count)"
            Write-Log "Log: $($script:LogPath)"
            if ($prefijo) { Write-Log "Prefijo aplicado: $prefijo" }

            $clusterHosts = Get-Cluster -Name $clusterName | Get-VMHost

            if ($esDistribuido) {
                $vds = Get-VDSwitch -Name $switchName -ErrorAction Stop
                Write-Log "vDS: $($vds.Name)"

                foreach ($esxi in $selectedHosts) {
                    try {
                        $hostObj = $clusterHosts | Where-Object { $_.Name -eq $esxi }
                        if (-not $hostObj) { continue }
                        $vdsHost = $vds.ExtensionData.Host | Where-Object { $_.Config.Host.Name -eq $esxi }
                        if (-not $vdsHost) {
                            if (-not $simular) {
                                Add-VDSwitchVMHost -VDSwitch $vds -VMHost $hostObj -ErrorAction Stop | Out-Null
                            }
                            Write-Log "  [Añadido] Host $esxi al vDS"
                        }
                    } catch {
                        Write-Log "  [Aviso] No se pudo añadir ${esxi}: $($_.Exception.Message)"
                    }
                }

                foreach ($vlan in $vlans.Validas) {
                    $nombreFinal = "$prefijo$($vlan.Nombre)"
                    $accion = ""
                    $errMsg = ""
                    try {
                        $pg = Get-VDPortgroup -VDSwitch $vds -Name $nombreFinal -ErrorAction SilentlyContinue
                        if ($pg) {
                            Write-Log "  [Omitido] PG distribuido $nombreFinal (VLAN $($vlan.VlanId)) ya existe"
                            $omitidos++; $accion = "Omitido"
                        } else {
                            if ($simular) {
                                Write-Log "  [SIMULADO] Crearía PG distribuido $nombreFinal (VLAN $($vlan.VlanId))"
                                $accion = "Simulado"
                            } else {
                                New-VDPortgroup -VDSwitch $vds -Name $nombreFinal -VlanId $vlan.VlanId -ErrorAction Stop | Out-Null
                                Write-Log "  [Creado] PG distribuido $nombreFinal (VLAN $($vlan.VlanId))"
                                $accion = "Creado"
                            }
                            $creados++
                        }
                    } catch {
                        Write-Log "  [Error] PG distribuido $nombreFinal : $($_.Exception.Message)"
                        $errores++; $accion = "Error"; $errMsg = $_.Exception.Message
                    }
                    [void]$resultados.Add([PSCustomObject]@{
                        Host = "(vDS)"; Switch = $switchName; Tipo = "vDS"
                        VLAN = $vlan.VlanId; Nombre = $nombreFinal
                        Accion = $accion; Error = $errMsg
                    })
                }
            } else {
                foreach ($esxi in $selectedHosts) {
                    Write-Log "--- Host: $esxi ---"
                    try {
                        $hostObj = $clusterHosts | Where-Object { $_.Name -eq $esxi }
                        if (-not $hostObj) {
                            Write-Log "  [Omitido] El host no pertenece al clúster"; $omitidos++; continue
                        }
                        $vsw = Get-VirtualSwitch -VMHost $hostObj -Name $switchName -ErrorAction SilentlyContinue
                        if (-not $vsw) {
                            Write-Log "  [Omitido] No existe el vSwitch $switchName"; $omitidos++; continue
                        }
                        if ($vsw.Nic.Count -eq 0) {
                            Write-Log "  [Aviso] El vSwitch no tiene adaptadores físicos"
                        }
                        foreach ($vlan in $vlans.Validas) {
                            $nombreFinal = "$prefijo$($vlan.Nombre)"
                            $accion = ""; $errMsg = ""
                            try {
                                $pg = Get-VirtualPortGroup -VMHost $hostObj -Name $nombreFinal -ErrorAction SilentlyContinue
                                if ($pg) {
                                    Write-Log "  [Omitido] PG $nombreFinal (VLAN $($vlan.VlanId)) ya existe"
                                    $omitidos++; $accion = "Omitido"
                                } else {
                                    if ($simular) {
                                        Write-Log "  [SIMULADO] Crearía PG $nombreFinal (VLAN $($vlan.VlanId))"
                                        $accion = "Simulado"
                                    } else {
                                        New-VirtualPortGroup -VirtualSwitch $vsw -Name $nombreFinal -VlanID $vlan.VlanId -ErrorAction Stop | Out-Null
                                        Write-Log "  [Creado] PG $nombreFinal (VLAN $($vlan.VlanId))"
                                        $accion = "Creado"
                                    }
                                    $creados++
                                }
                            } catch {
                                Write-Log "  [Error] PG $nombreFinal : $($_.Exception.Message)"
                                $errores++; $accion = "Error"; $errMsg = $_.Exception.Message
                            }
                            [void]$resultados.Add([PSCustomObject]@{
                                Host = $esxi; Switch = $switchName; Tipo = "vSwitch"
                                VLAN = $vlan.VlanId; Nombre = $nombreFinal
                                Accion = $accion; Error = $errMsg
                            })
                        }
                    } catch {
                        Write-Log "  [Error host] ${esxi}: $($_.Exception.Message)"
                        $errores++
                    }
                }
            }

            $csvPath = Join-Path $env:TEMP ("resultado_vlans_{0}.csv" -f (Get-Timestamp))
            $resultados | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8
            Write-Log "CSV exportado: $csvPath"

            $lblStatus.ForeColor = [System.Drawing.Color]::Green
            $lblStatus.Text = "Proceso completado. Creados: $creados | Omitidos: $omitidos | Errores: $errores"
            [System.Windows.Forms.MessageBox]::Show(
                "Proceso completado.`r`nCreados: $creados`r`nOmitidos: $omitidos`r`nErrores: $errores`r`n`r`nLog: $($script:LogPath)`r`nCSV: $csvPath",
                "Resultado", "OK", "Information")
        }
        catch {
            $lblStatus.ForeColor = [System.Drawing.Color]::Red
            $lblStatus.Text = "Error general: $($_.Exception.Message)"
            [System.Windows.Forms.MessageBox]::Show("Error general: $($_.Exception.Message)", "Error", "OK", "Error")
        }
        finally {
            $btnExecute.Enabled = $true
        }
    })

    [void]$form.ShowDialog()
}

# ============================================================
# FLUJO PRINCIPAL
# ============================================================
try {
    if (Show-LoginForm) {
        Show-MainForm
        Disconnect-VIServer -Confirm:$false -ErrorAction SilentlyContinue
    }
} catch {
    [System.Windows.Forms.MessageBox]::Show("Error inesperado: $($_.Exception.Message)", "Error fatal", "OK", "Error")
}
