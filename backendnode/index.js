const express = require('express')
const cors = require("cors")
const dotenv = require('dotenv')
const path = require('path')
const app = express()
app.disable('x-powered-by')

// Primero carga la configuración del archivo .env para que este disponible en las demás llamadas
dotenv.config({ path: path.resolve(__dirname, '.env') })

// Se requiere para entender los datos recibidos en JSON
app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff')
    res.setHeader('X-Frame-Options', 'DENY')
    res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin')
    next()
})

app.use(express.json())
app.use(express.urlencoded({ extended: false }))

// Se requiere si se accede desde un navegador web
var corsOptions = {
    origin: [
        "http://localhost:8080",
        "http://localhost:8081",
        "https://localhost:8443",
        "https://192.168.56.11"
    ],
    methods: "GET,PUT,POST,DELETE",
}
app.use(cors(corsOptions))

// Swagger
const swaggerUi = require('swagger-ui-express')
const swaggerFile = require('./swagger-output.json')
app.use('/swagger', swaggerUi.serve, swaggerUi.setup(swaggerFile))

// Bitacora
app.use(require('./middlewares/bitacora.middleware'))

// Rutas
app.use("/api/categorias", require('./routes/categorias.routes'))
app.use("/api/productos", require('./routes/productos.routes'))
app.use("/api/usuarios", require('./routes/usuarios.routes'))
app.use("/api/roles", require('./routes/roles.routes'))
app.use("/api/auth", require('./routes/auth.routes'))
app.use("/api/archivos", require('./routes/archivos.routes'))
app.use("/api/bitacora", require('./routes/bitacora.routes'))
app.use((req, res) => { res.status(404).send("Recurso no encontrado") })
// Middleware para el manejo de errores (Debe ser el último middleware a utilizar)
const errorhandler = require('./middlewares/errorhandler.middleware')
app.use(errorhandler)

// Inicia el servidor web en el puerto SERVER_PORT
const serverHost = process.env.SERVER_HOST || '127.0.0.1'
app.listen(process.env.SERVER_PORT, serverHost, () => {
    console.log(`Aplicación de ejemplo escuchando en ${serverHost}:${process.env.SERVER_PORT}`)
})
