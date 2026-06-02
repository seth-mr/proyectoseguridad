const multer = require("multer");

// Filtro para recibir unicamente imagenes JPG
const imageFilter = (req, file, cb) => {
    if (file.mimetype.startsWith("image/jpeg") && file.originalname.endsWith(".jpg")) {
        cb(null, true);
    } else {
        const error = new Error("Solo se permiten imagenes con extension JPG.");
        error.statusCode = 400;
        cb(error, false);
    }
};

// Se configura el almacenamiento para los archivos subidos
const storage = multer.diskStorage({
    destination: (req, file, cb) => {
        cb(null, "uploads/");
    },
    filename: (req, file, cb) => {
        cb(null, `${Date.now()}-${file.originalname}`);
    },
});

// Se crea la instancia de multer
const uploadFile = multer({
    storage: storage,
    fileFilter: imageFilter,
    limits: {
        fileSize: 2 * 1024 * 1024,
        files: 1
    }
});
module.exports = uploadFile;
