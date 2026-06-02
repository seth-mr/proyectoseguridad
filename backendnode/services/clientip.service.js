const requestIp = require('request-ip')
const net = require('node:net')

const FORWARDED_CLIENT_IP_HEADER = 'x-original-client-ip'
const HEADER_CANDIDATES = [
    FORWARDED_CLIENT_IP_HEADER,
    'x-forwarded-for',
    'x-real-ip',
    'cf-connecting-ip',
    'true-client-ip',
    'x-client-ip',
    'forwarded'
]

const obtienePrimerValorHeader = headerValue => {
    if (Array.isArray(headerValue))
        return obtienePrimerValorHeader(headerValue[0])

    return `${headerValue || ''}`
        .split(',')[0]
        .trim()
}

const obtenerValoresHeader = headerValue => {
    if (Array.isArray(headerValue))
        return headerValue.flatMap(obtenerValoresHeader)

    const texto = `${headerValue || ''}`.trim()
    if (!texto)
        return []

    return texto
        .split(',')
        .map(item => item.trim())
        .filter(Boolean)
}

const extraerIpDesdeForwarded = forwardedValue => {
    const valores = obtenerValoresHeader(forwardedValue)
    const candidatos = []

    for (const entrada of valores) {
        const segmentos = entrada.split(';').map(item => item.trim())
        for (const segmento of segmentos) {
            const [clave, ...resto] = segmento.split('=')
            if (!clave || resto.length === 0)
                continue

            if (clave.toLowerCase() !== 'for')
                continue

            const valor = resto.join('=').trim().replace(/^"|"$/g, '')
            if (valor)
                candidatos.push(valor)
        }
    }

    return candidatos
}

const normalizarIp = valor => {
    let ip = `${valor || ''}`.trim()
    if (!ip)
        return ''

    ip = ip.replace(/^"|"$/g, '')

    if (ip.startsWith('[') && ip.endsWith(']'))
        ip = ip.slice(1, -1)

    if (ip.toLowerCase().startsWith('::ffff:'))
        ip = ip.slice(7)

    const ultimoDosPuntos = ip.lastIndexOf(':')
    if (ultimoDosPuntos > -1 && ip.indexOf(':') === ultimoDosPuntos) {
        const posibleIp = ip.slice(0, ultimoDosPuntos)
        const posiblePuerto = ip.slice(ultimoDosPuntos + 1)
        if (net.isIP(posibleIp) && /^\d+$/.test(posiblePuerto))
            ip = posibleIp
    }

    return ip
}

const esIpValida = ip => net.isIP(ip) !== 0

const esPrivadaOLocal = ip => {
    if (!esIpValida(ip))
        return false

    if (ip === '::1')
        return true

    if (ip.includes(':')) {
        const lower = ip.toLowerCase()
        return lower.startsWith('fe80:')
            || lower.startsWith('fc')
            || lower.startsWith('fd')
    }

    if (ip.startsWith('10.'))
        return true

    if (ip.startsWith('127.'))
        return true

    if (ip.startsWith('192.168.'))
        return true

    if (ip.startsWith('169.254.'))
        return true

    if (/^172\.(1[6-9]|2\d|3[0-1])\./.test(ip))
        return true

    return false
}

const seleccionarMejorIp = candidatos => {
    const ipsNormalizadas = candidatos
        .map(normalizarIp)
        .filter(esIpValida)

    const publica = ipsNormalizadas.find(ip => !esPrivadaOLocal(ip))
    if (publica)
        return publica

    return ipsNormalizadas[0] || ''
}

const getClientIp = req => {
    const candidatos = []

    for (const headerName of HEADER_CANDIDATES) {
        const headerValue = req.headers?.[headerName]
        if (!headerValue)
            continue

        if (headerName === 'forwarded')
            candidatos.push(...extraerIpDesdeForwarded(headerValue))
        else
            candidatos.push(...obtenerValoresHeader(headerValue))
    }

    candidatos.push(obtienePrimerValorHeader(requestIp.getClientIp(req)))

    return seleccionarMejorIp(candidatos) || requestIp.getClientIp(req)
}

module.exports = {
    FORWARDED_CLIENT_IP_HEADER,
    getClientIp
}