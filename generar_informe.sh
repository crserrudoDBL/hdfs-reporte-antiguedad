#!/bin/bash


LANDING_PATH="/user/admin/prod/*/00-landing"
RAW_PATH="/gp_data/*/core/"

FECHA_LIMITE=$(date -d "6 months ago" "+%Y%m%d")

TOTAL_ARCHIVOS=0
TOTAL_ESPACIO=0
TOTAL_LANDING_ARCHIVOS=0
TOTAL_LANDING_ESPACIO=0
TOTAL_RAW_ARCHIVOS=0
TOTAL_RAW_ESPACIO=0

listar_archivos_antiguos() {
    local path=$1
    local tipo=$2

    echo "=== PROCESANDO: $tipo ==="
    echo "Buscando en: $path"

    local contador_comprimibles=0
    local espacio_comprimible=0

    local archivo_tipo_tmp="${ARCHIVO_SALIDA}.${tipo}.tmp"

    # Procesar y listar archivos (solo archivos, excluir directorios)

    #hdfs dfs -ls -R / 2>/dev/null | grep -i "$path" | awk -v limite="$FECHA_LIMITE" -v tipo="$tipo" '
    #cat /data/listado_HDFS-20251031.txt /root/salida.txt 2>/dev/null | grep -i "$path" | \
    #awk -v limite="$FECHA_LIMITE" -v tipo="$tipo" '
    #hdfs dfs -ls -R / 2>/dev/null | grep -i "$path" | awk -v limite="$FECHA_LIMITE" -v tipo="$tipo" '
    #hdfs dfs -ls -R / 2>/dev/null | grep -i "$path" | awk -v limite="$FECHA_LIMITE" -v tipo="$tipo" '
    hdfs dfs -ls -R "$path" 2>/dev/null | awk -v limite="$FECHA_LIMITE" -v tipo="$tipo" '
    function es_binario(ruta) {
        # Archivos que NO se deben comprimir (ya comprimidos o binarios)
        return (ruta ~ /\.parquet$|\.snappy$|\.orc$|\.avro$|\.zip$|\.gz$|\.bz2$|\.7z$|\.rar$|part-.*\.c000$|\/_SUCCESS$/)
    }
    function extraer_fecha_del_path(ruta) {
        # Buscar CUALQUIER patrón que parezca una fecha en el path

        # 1. Primero buscar patrones específicos conocidos
        if (match(ruta, /fecha_proceso=([0-9]{6,8})/, grupos)) {
            fecha = grupos[1]
            if (length(fecha) == 6) {
                return fecha "01"  # YYYYMM → YYYYMM01
            }
            return fecha  # YYYYMMDD
        }

        if (match(ruta, /part_date=([0-9]{8})/, grupos)) {
            return grupos[1]
        }

        # 2. Buscar CUALQUIER número de 6 u 8 dígitos que parezca fecha
        # Patrón para 8 dígitos (YYYYMMDD)
        if (match(ruta, /[^0-9]([0-9]{8})[^0-9]/, grupos)) {
            fecha = grupos[1]
            anio = substr(fecha, 1, 4)
            mes = substr(fecha, 5, 2)
            dia = substr(fecha, 7, 2)
            if (anio >= "2000" && anio <= "2099" && mes >= "01" && mes <= "12" && dia >= "01" && dia <= "31") {
                return fecha
            }
        }

        # Patrón para 6 dígitos (YYYYMM) - más común en nombres
        if (match(ruta, /[^0-9]([0-9]{6})[^0-9]/, grupos)) {
            fecha = grupos[1]
            anio = substr(fecha, 1, 4)
            mes = substr(fecha, 5, 2)
            if (anio >= "2000" && anio <= "2099" && mes >= "01" && mes <= "12") {
                return fecha "01"  # YYYYMM → YYYYMM01
            }
        }

        # 3. Último recurso: buscar cualquier 6 u 8 dígitos
        if (match(ruta, /[0-9]{8}/)) {
            fecha = substr(ruta, RSTART, 8)
            anio = substr(fecha, 1, 4)
            mes = substr(fecha, 5, 2)
            dia = substr(fecha, 7, 2)
            if (anio >= "2000" && anio <= "2099" && mes >= "01" && mes <= "12" && dia >= "01" && dia <= "31") {
                return fecha
            }
        }

        if (match(ruta, /[0-9]{6}/)) {
            fecha = substr(ruta, RSTART, 6)
            anio = substr(fecha, 1, 4)
            mes = substr(fecha, 5, 2)
            if (anio >= "2000" && anio <= "2099" && mes >= "01" && mes <= "12") {
                return fecha "01"
            }
        }

        return ""
    }
        function es_fecha_valida(fecha) {
                return (fecha ~ /^[0-9]{8}$/)
        }
        function calcular_mb(bytes) {
                return bytes / 1024 / 1024
        }
        function calcular_gb(bytes) {
                return bytes / 1024 / 1024 / 1024
        }
    {
        if (NF >= 8 && $1 ~ /^-/) {
            fecha = $6
            anio = substr(fecha,1,4)
            mes = substr(fecha,6,2)
            dia = substr(fecha,9,2)
            fecha_num = anio mes dia

            path_completo = $8
            for (i = 9; i <= NF; i++) {
                path_completo = path_completo " " $i
            }

            fecha_del_path = extraer_fecha_del_path(path_completo)

            if (es_fecha_valida(fecha_del_path) && fecha_del_path < limite) {
                fecha_para_analisis = fecha_del_path
                fuente_fecha = "PATH"
            } else {
                fecha_para_analisis = fecha_num
                fuente_fecha = "SISTEMA"
            }

            if (fecha_para_analisis < limite) {
                permisos = $1
                owner = $3
                group = $4
                size = $5
                fecha_mod = $6
                hora_mod = $7
                path = path_completo

                if(!es_binario(path)){
                    accion = "A_COMPRIMIR"
                } else {
                    accion = "A_HISTORIFICAR"
                }

                size_mb = calcular_mb(size)
                size_gb = calcular_gb(size)

                #comando_acceso = "hdfs dfs -stat \"%x\" \"" path "\" 2>/dev/null"
                #comando_acceso | getline ultimo_acceso
                #close(comando_acceso)

                #if (ultimo_acceso == "") {
                ultimo_acceso = "NO_DISPONIBLE"
                #}

                print tipo ";" path ";" size ";" sprintf("%.2f", size_mb) ";" sprintf("%.2f", size_gb) ";" owner ";" group ";" fecha_mod " " hora_mod ";" ultimo_acceso ";" permisos ";" accion


         }
        }
    }' > "$archivo_tipo_tmp"

    if [[ -f "$archivo_tipo_tmp" ]]; then
        contador_comprimibles=$(awk -F';' '$11 == "A_COMPRIMIR" {count++} END {print count+0}' "$archivo_tipo_tmp")
        espacio_comprimible=$(awk -F';' '$11 == "A_COMPRIMIR" {sum += $3} END {print sum+0}' "$archivo_tipo_tmp")

        echo "Archivos a comprimir: $contador_comprimibles"
        echo "Espacio comprimible: $(numfmt --to=iec $espacio_comprimible)"

        cat "$archivo_tipo_tmp" >> "$ARCHIVO_SALIDA.tmp"
        rm "$archivo_tipo_tmp"
    fi

    # Actualizar variables globales
    if [[ "$tipo" == "LANDING" ]]; then
        TOTAL_LANDING_ARCHIVOS=$contador_comprimibles
        TOTAL_LANDING_ESPACIO=$espacio_comprimible
    elif [[ "$tipo" == "RAW" ]]; then
        TOTAL_RAW_ARCHIVOS=$contador_comprimibles
        TOTAL_RAW_ESPACIO=$espacio_comprimible
    fi

    TOTAL_ARCHIVOS=$((TOTAL_ARCHIVOS + contador_comprimibles))
    TOTAL_ESPACIO=$((TOTAL_ESPACIO + espacio_comprimible))

}

mostrar_resumen_espacio() {
    echo ""
    echo "=== RESUMEN DE ESPACIO A COMPRIMIR==="
    echo "LANDING:"
    echo "  - Archivos: $TOTAL_LANDING_ARCHIVOS"
    echo "  - Espacio total: $(numfmt --to=iec $TOTAL_LANDING_ESPACIO) ($TOTAL_LANDING_ESPACIO bytes)"

    echo "RAW:"
    echo "  - Archivos: $TOTAL_RAW_ARCHIVOS"
    echo "  - Espacio total: $(numfmt --to=iec $TOTAL_RAW_ESPACIO) ($TOTAL_RAW_ESPACIO bytes)"

    echo "TOTAL A COMPRIMIR:"
    echo "  - Archivos: $TOTAL_ARCHIVOS"
    echo "  - Espacio total: $(numfmt --to=iec $TOTAL_ESPACIO) ($TOTAL_ESPACIO bytes)"


    if command -v bc >/dev/null 2>&1; then
        TOTAL_GB=$(echo "scale=2; $TOTAL_ESPACIO / 1024 / 1024 / 1024" | bc)
        LANDING_GB=$(echo "scale=2; $TOTAL_LANDING_ESPACIO / 1024 / 1024 / 1024" | bc)
        RAW_GB=$(echo "scale=2; $TOTAL_RAW_ESPACIO / 1024 / 1024 / 1024" | bc)
    else
        TOTAL_GB=$((TOTAL_ESPACIO / 1024 / 1024 / 1024))
        LANDING_GB=$((TOTAL_LANDING_ESPACIO / 1024 / 1024 / 1024))
        RAW_GB=$((TOTAL_RAW_ESPACIO / 1024 / 1024 / 1024))
    fi

    echo ""
    echo "=== EQUIVALENCIAS EN GB ==="
    echo "LANDING: $LANDING_GB GB"
    echo "RAW: $RAW_GB GB"
    echo "TOTAL: $TOTAL_GB GB"
}

ARCHIVO_SALIDA="archivos_antiguos_$(date +%Y%m%d).csv"

echo "TIPO;RUTA;TAMAÑO_BYTES;TAMAÑO_MB;TAMAÑO_GB;OWNER;GROUP;FECHA_HORA_MODIFICACION;ULTIMO_ACCESO;PERMISOS;ACCION" > "$ARCHIVO_SALIDA"
echo "Iniciando busqueda de archivos con antiguedad > 6 meses..."
echo "Fecha limite: $(date -d "1 year ago" "+%Y-%m-%d")"

listar_archivos_antiguos "$LANDING_PATH" "LANDING"
listar_archivos_antiguos "$RAW_PATH" "RAW"

if [[ -f "$ARCHIVO_SALIDA.tmp" ]]; then
    cat "$ARCHIVO_SALIDA.tmp" >> "$ARCHIVO_SALIDA"
    rm "$ARCHIVO_SALIDA.tmp"
fi

mostrar_resumen_espacio

echo ""
echo "=== AGREGANDO RESUMEN AL CSV ==="


echo "" >> "$ARCHIVO_SALIDA"
echo "RESUMEN;;;TOTAL_ARCHIVOS;TOTAL_ESPACIO_BYTES;TOTAL_ESPACIO_GB;;;FECHA_GENERACION" >> "$ARCHIVO_SALIDA"
echo "GENERAL;;;$TOTAL_ARCHIVOS;$TOTAL_ESPACIO;$TOTAL_GB GB;;;$(date "+%Y-%m-%d %H:%M:%S")" >> "$ARCHIVO_SALIDA"
echo "LANDING;;;$TOTAL_LANDING_ARCHIVOS;$TOTAL_LANDING_ESPACIO;$LANDING_GB GB;;;$(date "+%Y-%m-%d %H:%M:%S")" >> "$ARCHIVO_SALIDA"
echo "RAW;;;$TOTAL_RAW_ARCHIVOS;$TOTAL_RAW_ESPACIO;$RAW_GB GB;;;$(date "+%Y-%m-%d %H:%M:%S")" >> "$ARCHIVO_SALIDA"


echo ""
echo "========================================="
echo "Listado completado: $ARCHIVO_SALIDA"
echo "Total de archivos a procesar: $TOTAL_ARCHIVOS"
echo "Espacio total que podria liberarse: $(numfmt --to=iec $TOTAL_ESPACIO) ($TOTAL_GB GB)"
echo "========================================="

