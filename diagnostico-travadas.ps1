# Diagnostico de travadas (somente leitura - nao altera nada no PC)
# Como rodar: clique com o botao direito no Iniciar > "Terminal (Admin)" e execute:
#   powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\Downloads\diagnostico-travadas.ps1"
# O resultado vai para: Area de Trabalho\diagnostico-travadas.txt

$out = Join-Path ([Environment]::GetFolderPath('Desktop')) 'diagnostico-travadas.txt'
$r = New-Object System.Collections.Generic.List[string]
function Add($t) { $r.Add([string]$t) }
function Sec($t) { Add ''; Add "===== $t =====" }

Sec 'BIOS / Placa-mae'
$b = Get-CimInstance Win32_BIOS
$mb = Get-CimInstance Win32_BaseBoard
Add "Placa: $($mb.Manufacturer) $($mb.Product)"
Add "BIOS: $($b.SMBIOSBIOSVersion)  Data: $($b.ReleaseDate)"

Sec 'CPU'
Get-CimInstance Win32_Processor | ForEach-Object { Add "$($_.Name)  Clock max: $($_.MaxClockSpeed) MHz" }

Sec 'RAM (Speed = XMP do pente, Configured = velocidade real)'
Get-CimInstance Win32_PhysicalMemory | ForEach-Object {
  Add ("Slot {0}: {1} GB  Speed {2}  Configured {3}  {4} {5}" -f $_.DeviceLocator, ($_.Capacity/1GB), $_.Speed, $_.ConfiguredClockSpeed, $_.Manufacturer, $_.PartNumber)
}

Sec 'GPU / Monitor'
Get-CimInstance Win32_VideoController | ForEach-Object {
  Add "$($_.Name)  Driver $($_.DriverVersion) ($($_.DriverDate))  Refresh atual: $($_.CurrentRefreshRate) Hz  Res: $($_.CurrentHorizontalResolution)x$($_.CurrentVerticalResolution)"
}

Sec 'TPM (fTPM AMD causa travadas em BIOS antigas)'
try { $t = Get-Tpm; Add "Presente: $($t.TpmPresent)  Fabricante: $($t.ManufacturerIdTxt)  Versao: $($t.ManufacturerVersion)" } catch { Add 'Nao foi possivel ler (rode como Admin)' }

Sec 'Plano de energia'
Add (powercfg /getactivescheme)

Sec 'Erros WHEA (hardware/instabilidade) - ultimos 30 dias'
$whea = Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WHEA-Logger'; StartTime=(Get-Date).AddDays(-30)} -ErrorAction SilentlyContinue
Add "Total: $(@($whea).Count)"
$whea | Select-Object -First 5 | ForEach-Object { Add "$($_.TimeCreated)  ID $($_.Id)  $($_.Message.Split([Environment]::NewLine)[0])" }

Sec 'Mouses detectados'
Get-PnpDevice -Class Mouse -PresentOnly -ErrorAction SilentlyContinue | ForEach-Object { Add "$($_.FriendlyName)  [$($_.InstanceId)]" }

Sec 'Softwares de mouse/RGB/overlay rodando'
$suspeitos = 'lghub','LGHUB','Synapse','Razer','iCUE','Corsair','SteelSeries','GGEngine','Armoury','RGBFusion','GCC','SignalRgb','OpenRGB','Discord','NVIDIA Overlay','nvcontainer','MSIAfterburner','RTSS','Wallpaper','obs64','XboxGameBar','GameBar','Overwolf','Medal','Outplayed'
Get-Process | Where-Object { $n = $_.ProcessName; $suspeitos | Where-Object { $n -like "*$_*" } } |
  Sort-Object ProcessName -Unique | ForEach-Object { Add "$($_.ProcessName)  RAM: $([math]::Round($_.WorkingSet64/1MB)) MB" }

Sec 'Top 10 processos por CPU (tempo acumulado)'
Get-Process | Sort-Object CPU -Descending | Select-Object -First 10 | ForEach-Object { Add ("{0}  CPU {1:N0}s  RAM {2} MB" -f $_.ProcessName, $_.CPU, [math]::Round($_.WorkingSet64/1MB)) }

Sec 'Programas na inicializacao'
Get-CimInstance Win32_StartupCommand | ForEach-Object { Add "$($_.Name)  ->  $($_.Command)" }

Sec 'Configuracoes do Windows'
function Reg($p, $n) { try { (Get-ItemProperty -Path $p -Name $n -ErrorAction Stop).$n } catch { 'nao definido' } }
Add "Precisao do ponteiro (MouseSpeed, 1=ligado): $(Reg 'HKCU:\Control Panel\Mouse' 'MouseSpeed')"
Add "Game DVR gravacao (AppCaptureEnabled): $(Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled')"
Add "Game DVR (GameDVR_Enabled): $(Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled')"
Add "HAGS (HwSchMode, 2=ligado): $(Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode')"
Add "Modo de Jogo (AutoGameModeEnabled): $(Reg 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled')"
try {
  $dg = Get-CimInstance -ClassName Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard -ErrorAction Stop
  Add "VBS (0=off, 2=rodando): $($dg.VirtualizationBasedSecurityStatus)"
} catch { Add 'VBS: nao foi possivel ler' }

Sec 'Windows'
$os = Get-CimInstance Win32_OperatingSystem
Add "$($os.Caption) build $($os.BuildNumber)  Ultimo boot: $($os.LastBootUpTime)"

$r | Out-File -FilePath $out -Encoding UTF8
Write-Host "Pronto. Arquivo gerado em: $out"
