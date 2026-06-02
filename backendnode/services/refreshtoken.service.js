const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const { usuario, rol, Sequelize } = require('../models');

const refreshJwtSecret = process.env.REFRESH_TOKEN_SECRET || `${process.env.JWT_SECRET}:refresh`;
const REFRESH_TOKEN_EXPIRACION = process.env.REFRESH_TOKEN_EXPIRACION || '7d';
const tokensRevocados = new Set();

const createHttpError = (statusCode, message) => {
    const error = new Error(message);
    error.statusCode = statusCode;
    return error;
};

const creaRefreshToken = async usuarioid => {
    const jti = crypto.randomUUID();
    return jwt.sign({
        usuarioid,
        jti,
        type: 'refresh',
        iss: 'ServidorFeiJWT',
        aud: 'ClientesFeiJWT'
    },
        refreshJwtSecret, {
        expiresIn: REFRESH_TOKEN_EXPIRACION
    });
};

const rotaRefreshToken = async token => {
    let decodedToken;
    try {
        decodedToken = jwt.verify(token, refreshJwtSecret);
    } catch (error) {
        throw createHttpError(401, 'Refresh token invalido o expirado.');
    }

    if (decodedToken.type !== 'refresh' || tokensRevocados.has(decodedToken.jti))
        throw createHttpError(401, 'Refresh token invalido o expirado.');

    tokensRevocados.add(decodedToken.jti);

    const data = await usuario.findByPk(decodedToken.usuarioid, {
        attributes: ['id', 'email', 'nombre', [Sequelize.col('rol.nombre'), 'rol']],
        include: { model: rol, attributes: [] },
        raw: true
    });

    if (!data)
        throw createHttpError(401, 'Refresh token invalido o expirado.');

    const nuevo = await creaRefreshToken(data.id);

    return {
        usuario: data,
        refreshToken: nuevo
    };
};

const revocaRefreshToken = async token => {
    if (!token)
        return false;

    try {
        const decodedToken = jwt.verify(token, refreshJwtSecret);
        tokensRevocados.add(decodedToken.jti);
        return true;
    } catch (error) {
        return false;
    }
};

module.exports = {
    creaRefreshToken,
    rotaRefreshToken,
    revocaRefreshToken
};
