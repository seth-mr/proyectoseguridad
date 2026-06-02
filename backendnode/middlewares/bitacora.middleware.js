const ClaimTypes = require('../config/claimtypes')
const { bitacora } = require('../models')
const { getClientIp } = require('../services/clientip.service')
const { isEmail } = require('../services/requestvalidation.service')

const normalizaValor = value => `${value || ''}`.trim()

const extraeEmail = value => {
    const texto = normalizaValor(value)
    if (!texto)
        return null

    if (isEmail(texto.toLowerCase()))
        return texto.toLowerCase()

    const primerSegmento = texto.split(':')[0].trim()
    if (isEmail(primerSegmento.toLowerCase()))
        return primerSegmento.toLowerCase()

    return null
}

const obtieneUsuarioBitacora = (req, id, usuarioOverride) => {
    const candidatos = [
        usuarioOverride,
        req.decodedToken?.[ClaimTypes.Name],
        req.body?.email,
        req.params?.email,
        req.query?.email,
        id
    ]

    for (const candidato of candidatos) {
        const email = extraeEmail(candidato)
        if (email)
            return email
    }

    return 'invitado'
}

const bitacoralogger = (req, res, next) => {
    // Obtiene la IP de la petición
    const ip = getClientIp(req)

    req.bitacora = async (accion, id, usuarioOverride = null) => {
        const email = obtieneUsuarioBitacora(req, id, usuarioOverride)

        // Guarda la operacion
        await bitacora.create({
            accion: accion, elementoid: id, ip: ip, usuario: email, fecha: new Date()
        })
    }
    next()
}

module.exports = bitacoralogger
