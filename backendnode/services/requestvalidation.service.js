const createHttpError = (statusCode, message) => {
    const error = new Error(message);
    error.statusCode = statusCode;
    return error;
};

const isPlainObject = value => value !== null && typeof value === 'object' && !Array.isArray(value);

const requirePlainBody = body => {
    if (!isPlainObject(body))
        throw createHttpError(400, 'El cuerpo de la peticion debe ser un objeto JSON.');

    return body;
};

const normalizeString = value => typeof value === 'string' ? value.trim() : '';

const normalizeEmail = value => normalizeString(value).toLowerCase();

const isEmail = value => {
    if (typeof value !== 'string' || value.length === 0)
        return false;

    if (/\s/.test(value))
        return false;

    const atIndex = value.indexOf('@');
    if (atIndex <= 0 || atIndex !== value.lastIndexOf('@') || atIndex === value.length - 1)
        return false;

    const domain = value.slice(atIndex + 1);
    if (!domain.includes('.') || domain.startsWith('.') || domain.endsWith('.'))
        return false;

    return domain.split('.').every(part => part.length > 0);
};

const requireNonEmptyString = (value, fieldName, maxLength = null) => {
    if (typeof value !== 'string' || value.trim().length === 0)
        throw createHttpError(400, `El campo ${fieldName} es obligatorio.`);

    const normalized = value.trim();
    if (maxLength !== null && normalized.length > maxLength)
        throw createHttpError(400, `El campo ${fieldName} no puede exceder ${maxLength} caracteres.`);

    return normalized;
};

const rejectUnsafeMarkup = (value, fieldName) => {
    if (typeof value === 'string' && /[<>]/.test(value))
        throw createHttpError(400, `El campo ${fieldName} contiene caracteres no permitidos.`);
};

const rejectUnknownFields = (body, allowedFields) => {
    if (!isPlainObject(body))
        return;

    const allowed = new Set(allowedFields);
    const unknown = Object.keys(body).filter(key => !allowed.has(key));
    if (unknown.length > 0)
        throw createHttpError(400, `Campos no permitidos: ${unknown.join(', ')}.`);
};

const isPositiveInteger = value => {
    if (Number.isInteger(value))
        return value > 0;

    if (typeof value !== 'string')
        return false;

    if (!/^\d+$/.test(value))
        return false;

    const numberValue = Number(value);
    return Number.isSafeInteger(numberValue) && numberValue > 0;
};

const requirePositiveInteger = (value, fieldName) => {
    if (!isPositiveInteger(value))
        throw createHttpError(400, `El campo ${fieldName} debe ser un entero positivo.`);

    return Number(value);
};

const truncate = (value, maxLength = 255) => {
    const text = value == null ? '' : String(value);
    return text.length > maxLength ? text.substring(0, maxLength) : text;
};

module.exports = {
    createHttpError,
    isPlainObject,
    requirePlainBody,
    normalizeString,
    normalizeEmail,
    isEmail,
    requireNonEmptyString,
    rejectUnsafeMarkup,
    rejectUnknownFields,
    isPositiveInteger,
    requirePositiveInteger,
    truncate
};
