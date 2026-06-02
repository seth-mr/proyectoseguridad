const { producto, categoria, Sequelize } = require('../models');
const { body, validationResult } = require('express-validator');
const { isPositiveInteger, requirePlainBody, requirePositiveInteger, rejectUnknownFields } = require('../services/requestvalidation.service')
const Op = Sequelize.Op

let self = {}

const validationError = errors => {
    const error = new Error(JSON.stringify(errors.array()))
    error.statusCode = 400
    return error
}

const findByPositivePk = async (model, id) => {
    if (!isPositiveInteger(id))
        return null

    return model.findByPk(Number(id))
}

self.productoValidator = [
    body('titulo', 'El campo titulo debe ser texto').isString().bail(),
    body('titulo', 'El campo titulo es obligatorio').trim().not().isEmpty().bail(),
    body('titulo', 'El campo titulo debe tener maximo 255 caracteres').isLength({ max: 255 }).bail(),
    body('titulo', 'El campo titulo contiene caracteres no permitidos').matches(/^[\p{L}\p{N}\s._-]+$/u),
    body('descripcion', 'El campo descripcion debe ser texto').isString().bail(),
    body('descripcion', 'El campo descripcion es obligatorio').trim().not().isEmpty().bail(),
    body('descripcion', 'El campo descripcion debe tener maximo 2000 caracteres').isLength({ max: 2000 }).bail(),
    body('descripcion', 'El campo descripcion contiene caracteres no permitidos').not().matches(/[<>]/),
    body('precio', 'El campo precio es obligatorio').not().isEmpty().bail(),
    body('precio', 'El campo precio debe ser un decimal valido').isDecimal({ force_decimal: false, decimal_digits: '0,2' }).bail(),
    body('precio', 'El campo precio debe estar entre 0.01 y 99999999.99').isFloat({ min: 0.01, max: 99999999.99 }),
    body('archivoid').optional({ nullable: true }).isInt({ min: 1 }).withMessage('El campo archivoid debe ser un entero positivo'),
]

// GET: api/productos
self.getAll = async function (req, res, next) {
    try {
        // Recibe el parametro de busqueda
        const { s } = req.query

        // Filtro para buscar
        const filters = {}
        if (typeof s === 'string' && s.length > 0) {
            filters.titulo = {
                [Op.like]: `%${s.substring(0, 255)}%`
            }
        }

        let data = await producto.findAll({
            where: filters,
            attributes: [['id', 'productoId'], 'titulo', 'descripcion', 'precio', 'archivoid'],
            include: [{
                model: categoria,
                as: 'categorias',
                attributes: [['id', 'categoriaId'], 'nombre', 'protegida'],
                through: { attributes: [] }
            }],
            subQuery: false
        })
        return res.status(200).json(data)
    } catch (error) {
        next(error)
    }
}

// GET: api/productos/5
self.get = async function (req, res, next) {
    try {
        let id = req.params.id
        if (!isPositiveInteger(id))
            return res.status(404).send()

        let data = await producto.findByPk(Number(id), {
            attributes: [['id', 'productoId'], 'titulo', 'descripcion', 'precio', 'archivoid'],
            include: [{
                model: categoria,
                as: 'categorias',
                attributes: [['id', 'categoriaId'], 'nombre', 'protegida'],
                through: { attributes: [] }
            }]
        })
        if (data)
            res.status(200).json(data)
        else
            res.status(404).send()
    } catch (error) {
        next(error)
    }
}

// POST: api/productos
self.create = async function (req, res, next) {
    try {
        const errors = validationResult(req)
        if (!errors.isEmpty()) throw validationError(errors);
        rejectUnknownFields(req.body, ['titulo', 'descripcion', 'precio', 'archivoid'])

        let data = await producto.create({
            titulo: req.body.titulo,
            descripcion: req.body.descripcion,
            precio: req.body.precio,
            archivoid: req.body.archivoid || null
        })
        // Bitacora
        req.bitacora("producto.crear", data.id)
        res.status(201).json(data)
    } catch (error) {
        next(error)
    }
}

// PUT: api/productos/5
self.update = async function (req, res, next) {
    try {
        const errors = validationResult(req)
        if (!errors.isEmpty()) throw validationError(errors);
        rejectUnknownFields(req.body, ['titulo', 'descripcion', 'precio', 'archivoid'])

        let id = req.params.id
        if (!isPositiveInteger(id))
            return res.status(404).send()

        const body = {
            titulo: req.body.titulo,
            descripcion: req.body.descripcion,
            precio: req.body.precio,
            archivoid: req.body.archivoid || null
        }
        let data = await producto.update(body, { where: { id: Number(id) } })
        if (data[0] === 0)
            return res.status(404).send()

        // Bitacora
        req.bitacora("producto.editar", id)
        res.status(204).send()
    } catch (error) {
        next(error)
    }
}

// DELETE: api/productos/5
self.delete = async function (req, res, next) {
    try {
        let id = req.params.id
        let data = await findByPositivePk(producto, id)
        if (!data)
            return res.status(404).send()

        data = await producto.destroy({ where: { id: Number(id) } })
        if (data === 1) {
            // Bitacora
            req.bitacora("producto.eliminar", id)
            return res.status(204).send()
        }
        res.status(404).send()
    } catch (error) {
        next(error)
    }
}

// POST: api/productos/5/categoria
self.asignaCategoria = async function (req, res, next) {
    try {
        const body = requirePlainBody(req.body)
        const productoId = requirePositiveInteger(req.params.id, 'productoId')
        const categoriaId = requirePositiveInteger(body.categoriaid, 'categoriaid')

        let itemToAssign = await categoria.findByPk(categoriaId);
        if (!itemToAssign) return res.status(404).send()

        let item = await producto.findByPk(productoId);
        if (!item) return res.status(404).send()

        await item.addCategoria(itemToAssign)
        // Bitacora
        req.bitacora("productocategoria.agregar", `${productoId}:${categoriaId}`)
        res.status(204).send()
    } catch (error) {
        next(error)
    }
}

// DELETE: api/productos/5/categoria/1
self.eliminaCategoria = async function (req, res, next) {
    try {
        const productoId = requirePositiveInteger(req.params.id, 'productoId')
        const categoriaId = requirePositiveInteger(req.params.categoriaid, 'categoriaid')

        let itemToRemove = await categoria.findByPk(categoriaId);
        if (!itemToRemove) return res.status(404).send()

        let item = await producto.findByPk(productoId);
        if (!item) return res.status(404).send()

        await item.removeCategoria(itemToRemove)
        // Bitacora
        req.bitacora("productocategoria.remover", `${productoId}:${categoriaId}`)
        res.status(204).send()
    } catch (error) {
        next(error)
    }
}

module.exports = self
