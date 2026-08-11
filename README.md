# Generador de Informe de Archivos Antiguos en HDFS (`generar_informe.sh`)

## 🎯 Objetivo
El propósito principal del script es ayudar en las tareas de mantenimiento y liberación de espacio en el clúster HDFS, identificando archivos de texto plano antiguos que pueden ser comprimidos y separándolos de aquellos que ya se encuentran en formatos binarios u optimizados.

## ⚙️ Funcionamiento

El script inspecciona de forma recursiva dos rutas principales:
1. **Landing Zone:** `/user/admin/prod/*/00-landing`
2. **Raw/Core Zone:** `/gp_data/*/core/`

Para cada archivo encontrado, realiza las siguientes validaciones:
* **Extracción de Fechas:** Intenta deducir la fecha del archivo a partir de su ruta (PATH), buscando patrones como `fecha_proceso=YYYYMMDD`, `part_date=YYYYMMDD`, o secuencias numéricas de 6 u 8 dígitos. Si no encuentra una fecha válida en la ruta, utiliza la fecha de última modificación del archivo en HDFS.
* **Filtro de Antigüedad:** Compara la fecha obtenida contra un límite establecido (por defecto, 6 meses atrás).
* **Clasificación de Archivos:**
  * **Binarios / Comprimidos:** Archivos con extensiones `.parquet`, `.snappy`, `.orc`, `.avro`, `.zip`, `.gz`, `.bz2`, `.7z`, `.rar`, etc. Se etiquetan bajo la acción **`A_HISTORIFICAR`**. No se suman al cálculo de espacio liberable.
  * **Texto Plano / No Binarios:** Cualquier otro archivo se etiqueta bajo la acción **`A_COMPRIMIR`**. Estos se contabilizan para calcular el potencial de espacio a liberar.

## 📋 Requisitos
* Entorno Linux con Bash.
* Acceso a un clúster HDFS con el comando `hdfs dfs` disponible y configurado en el `$PATH`.
* Utilidades estándar de Linux: `awk`, `date`, `numfmt`.
* (Opcional) `bc` para cálculos precisos de decimales en gigabytes.

## 🚀 Uso

Simplemente otorga permisos de ejecución al script y ejecútalo:

```bash
chmod +x generar_informe.sh
./generar_informe.sh
```

## 📊 Salida de Datos

### 1. Resumen en Consola
Durante y después de la ejecución, el script imprimirá en pantalla:
* Las rutas que se están procesando.
* La cantidad de archivos a comprimir por zona.
* El espacio total y por zona que se podría liberar (en Bytes y GB).

### 2. Archivo CSV Resultante
El script genera un archivo CSV en el directorio actual con el nombre `archivos_antiguos_YYYYMMDD.csv` (ej. `archivos_antiguos_20260811.csv`).

El archivo contiene las siguientes columnas:
* `TIPO`: La zona del archivo (LANDING o RAW).
* `RUTA`: El path completo en HDFS.
* `TAMAÑO_BYTES`: Tamaño exacto del archivo en bytes.
* `TAMAÑO_MB`: Tamaño calculado en Megabytes.
* `TAMAÑO_GB`: Tamaño calculado en Gigabytes.
* `OWNER`: Usuario propietario.
* `GROUP`: Grupo propietario.
* `FECHA_HORA_MODIFICACION`: Fecha y hora de la última modificación en HDFS.
* `ULTIMO_ACCESO`: Por defecto "NO_DISPONIBLE" (deshabilitado por rendimiento).
* `PERMISOS`: Permisos del archivo.
* `ACCION`: Determina si es `A_COMPRIMIR` o `A_HISTORIFICAR`.

Al final del archivo CSV, se anexa un pequeño cuadro de resumen con los totales globales, de la zona LANDING y de la zona RAW.

