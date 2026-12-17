# Changelog

Todos los cambios relevantes de este proyecto se documentan en este archivo.

El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/)
y este proyecto se adhiere a [Semantic Versioning](https://semver.org/lang/es/).

## [1.0.0] - 2026-XX-XX

### Añadido
- Interfaz gráfica (WinForms) en dos fases: autenticación en vCenter y selección de parámetros.
- Conexión a vCenter con validación de credenciales y reintento sin cerrar la ventana.
- Desplegable de clústeres poblado dinámicamente desde el inventario de vCenter.
- Desplegable de vSwitch/vDS dependiente del clúster seleccionado.
- Lista de hosts del clúster con selección múltiple (`Ctrl+clic`).
- Botones rápidos de selección de hosts: `Todos`, `Ninguno`, `Invertir`.
- Soporte para **vSwitch estándar** (`New-VirtualPortGroup`) y **vSwitch distribuido / vDS** (`New-VDPortgroup`).
- Campo opcional de **prefijo** para el nombre del port group.
- **Modo simulación (dry-run)** que valida y registra lo que se haría sin modificar el entorno.
- **Validación previa del fichero `vlans.txt`**:
  - Detección de líneas con formato inesperado.
  - Detección de nombres de red que parecen IPs.
  - Detección de VLAN IDs fuera de rango (1–4094).
  - Detección de duplicados por nombre y por VLAN ID.
- **Confirmación previa** antes de ejecutar con resumen de la operación.
- **Log persistente** a fichero `.log` en `%TEMP%` con marca de tiempo.
- **Exportación a CSV** del resultado (`Host, Switch, Tipo, VLAN, Nombre, Accion, Error`).
- Orden alfabético de hosts y VLANs.
- Manejo de errores por host, por VLAN y por VMkernel para no abortar todo el proceso.
- Resumen final en ventana con contadores de creados, omitidos y errores.

### Corregido
- Parseo robusto de `vlans.txt` mediante `Split('-')` tras eliminar el guion inicial, evitando que la IP/máscara se tome como nombre de VLAN.
- Eliminada la creación automática de VMkernel (vMotion/Administración) por su complejidad y baja fiabilidad; se centra el script en grupos de puertos.
- Corregido el error de parser `Variable reference is not valid` usando `${var}` cuando la variable va seguida de `:`.
- Corregido el bloque `try/catch` incompleto que provocaba `MissingCatchOrFinally` al pegar fragmentos.
- Eliminado `$form.Refresh()` dentro de bucles largos que podía provocar cierres inesperados de la aplicación.
- Corregido el parámetro de `Set-VMHostNetworkAdapter` (`-VMHostNetworkAdapter` en lugar de `-VirtualNic`) en la fase de VMkernel, ya retirada.

### Notas
- La parte de creación de VMkernel se eliminó por considerarse un caso muy concreto y poco fiable en entornos mixtos.
- Compatible con PowerShell 5.1 y el módulo `VMware.PowerCLI`.