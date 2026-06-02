const router = require('express').Router()
const auth = require('../controllers/auth.controller')
const Authorize = require('../middlewares/auth.middleware')

// POST: api/auth
router.post('/', auth.login)

// POST: api/auth/refresh
router.post('/refresh', auth.refresh)

// POST: api/auth/logout
router.post('/logout', auth.logout)

// POST: api/auth/registro
router.post('/registro', (req, res, next) => {
	if (req.body === null || typeof req.body !== 'object' || Array.isArray(req.body)) return next();
	const { nombre, email, rol, codigohash } = req.body;
	// Validar campos vacíos o undefined
	if (!nombre || typeof nombre !== 'string' || nombre.trim() === '') {
		return res.status(400).json({ message: 'El nombre es obligatorio y no puede estar vacío.' });
	}
	if (!rol || typeof rol !== 'string' || rol.trim() === '') {
		return res.status(400).json({ message: 'El rol es obligatorio y no puede estar vacío.' });
	}
	if (!email || typeof email !== 'string' || email.trim() === '') {
		return res.status(400).json({ message: 'El email es obligatorio y no puede estar vacío.' });
	}
	if (!codigohash || typeof codigohash !== 'string' || codigohash.trim() === '') {
		return res.status(400).json({ message: 'El codigo hash es obligatorio y no puede estar vacío.' });
	}
	// Validar longitudes máximas
	if (nombre.length > 255) return res.status(400).json({ message: 'El nombre no puede exceder 255 caracteres.' });
	if (rol.length > 255) return res.status(400).json({ message: 'El rol no puede exceder 255 caracteres.' });
	if (email.length > 40) return res.status(400).json({ message: 'El email no puede exceder 40 caracteres.' });
	if (codigohash.length > 60) return res.status(400).json({ message: 'El codigo hash no puede exceder 60 caracteres.' });
	next();
}, auth.requestRegistration)

// POST: api/auth/registro/verificar
router.post('/registro/verificar', auth.verifyRegistration)

// GET: api/auth/tiempo
router.get('/tiempo', Authorize('Usuario,Administrador'), auth.tiempo)

module.exports = router
