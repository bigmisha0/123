#!/bin/bash

# Функция проверки прав суперпользователя
check_privileges() {
    if [[ $EUID -ne 0 ]]; then
        echo "Error: This script must be run with superuser privileges (sudo)."
        exit 1
    fi
}

# Функция валидации IPv4-адреса (октета)
validate_octet() {
    local octet=$1
    if ! [[ $octet =~ ^([0-9]|[1-9][0-9]|1[0-9]{2}|2[0-4][0-9]|25[0-5])$ ]]; then
        return 1
    fi
    return 0
}

# Функция валидации интерфейса
validate_interface() {
    local interface=$1
    if [[ -z "$interface" ]] || ! ip link show "$interface" &> /dev/null; then
        return 1
    fi
    return 0
}

# Функция сканирования одного IP
scan_single_ip() {
    local ip=$1
    echo "[*] IP : $ip"
    arping -c 3 -i "$INTERFACE" "$ip" 2> /dev/null
}

# Функция сканирования подсети
scan_subnet() {
    local prefix=$1
    local subnet=$2
    for host in {1..255}; do
        local ip="${prefix}.${subnet}.${host}"
        scan_single_ip "$ip"
    done
}

# Функция полного сканирования
full_scan() {
    local prefix=$1
    for subnet in {1..255}; do
        scan_subnet "$prefix" "$subnet"
    done
}

# Основная функция выполнения
main() {
    # Проверка привилегий
    check_privileges

    # Обязательные параметры
    PREFIX="${1:-NOT_SET}"
    INTERFACE="${2:-}"

    # Проверка обязательных параметров
    [[ "$PREFIX" = "NOT_SET" ]] && { echo "PREFIX must be passed as first positional argument"; exit 1; }
    if [[ -z "$INTERFACE" ]]; then
        echo "INTERFACE must be passed as second positional argument"
        exit 1
    fi

    # Валидация PREFIX (первые два октета)
    IFS='.' read -r -a prefix_parts <<< "$PREFIX"
    if [[ ${#prefix_parts[@]} -ne 2 ]]; then
        echo "PREFIX must contain exactly two octets (e.g., 192.168)"
        exit 1
    fi
    for octet in "${prefix_parts[@]}"; do
        if ! validate_octet "$octet"; then
            echo "Invalid octet in PREFIX: $octet"
            exit 1
        fi
    done

    # Валидация интерфейса
    if ! validate_interface "$INTERFACE"; then
        echo "Invalid or non-existent network interface: $INTERFACE"
        exit 1
    fi

    # Обработка дополнительных параметров
    SUBNET="${3:-}"
    HOST="${4:-}"

    # Валидация SUBNET, если задан
    if [[ -n "$SUBNET" ]]; then
        if ! validate_octet "$SUBNET"; then
            echo "Invalid SUBNET value: $SUBNET"
            exit 1
        fi
    fi

    # Валидация HOST, если задан
    if [[ -n "$HOST" ]]; then
        if ! validate_octet "$HOST"; then
            echo "Invalid HOST value: $HOST"
            exit 1
        fi
    fi

    # Логика выполнения в зависимости от переданных параметров
    if [[ -n "$SUBNET" && -n "$HOST" ]]; then
        # Сканирование одного IP-адреса
        local ip="${PREFIX}.${SUBNET}.${HOST}"
        echo "[*] Scanning single IP: $ip"
        scan_single_ip "$ip"
    elif [[ -n "$SUBNET" ]]; then
        # Сканирование одной подсети
        echo "[*] Scanning subnet ${PREFIX}.${SUBNET}.0/24"
        scan_subnet "$PREFIX" "$SUBNET"
    else
        # Полное сканирование всех подсетей
        echo "[*] Full scan of all subnets for prefix $PREFIX"
        full_scan "$PREFIX"
    fi
}

# Запуск основной функции с переданными аргументами
main "$@"
