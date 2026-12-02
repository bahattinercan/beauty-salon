const fs = require('fs');
const multer = require('multer');
const { v4: uuid } = require('uuid');

const UPLOAD_DEST = process.env.UPLOAD_DEST || './uploads';

// #12 — Depolanan uzantı yalnız doğrulanan MIME tipinden türetilir; istemcinin
// gönderdiği dosya adı (x.html, x.svg, x.exe …) hiçbir zaman uzantıya sızmaz.
// Uzantı haritası tek doğruluk kaynağıdır: izin listeleri bu haritanın anahtarlarıdır.
const IMAGE_EXTENSIONS = {
  'image/jpeg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
  'image/gif': '.gif',
};

const VIDEO_EXTENSIONS = {
  'video/mp4': '.mp4',
  'video/webm': '.webm',
  'video/ogg': '.ogv',
  'video/quicktime': '.mov',
};

const EXTENSIONS_BY_MIMETYPE = { ...IMAGE_EXTENSIONS, ...VIDEO_EXTENSIONS };

const ALLOWED_TYPES = Object.keys(IMAGE_EXTENSIONS);
const ALLOWED_VIDEO_TYPES = Object.keys(VIDEO_EXTENSIONS);
const MAX_SIZE = parseInt(process.env.MAX_FILE_SIZE, 10) || 5 * 1024 * 1024;
const MAX_VIDEO_SIZE = parseInt(process.env.MAX_VIDEO_SIZE, 10) || 50 * 1024 * 1024;
const MAX_FILE_COUNT = 10;

fs.mkdirSync(UPLOAD_DEST, { recursive: true });

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => {
    cb(null, UPLOAD_DEST);
  },
  filename: (_req, file, cb) => {
    const ext = EXTENSIONS_BY_MIMETYPE[file.mimetype];
    if (!ext) {
      const error = new Error('Desteklenmeyen dosya tipi');
      error.statusCode = 400;
      return cb(error);
    }
    cb(null, `${uuid()}${ext}`);
  },
});

const fileFilter = (_req, file, cb) => {
  if (!ALLOWED_TYPES.includes(file.mimetype)) {
    const error = new Error('Sadece JPEG, PNG, WebP ve GIF dosyaları yüklenebilir');
    error.statusCode = 400;
    return cb(error);
  }
  cb(null, true);
};

const uploadSingle = multer({ storage, fileFilter, limits: { fileSize: MAX_SIZE } }).single('file');
const uploadMultiple = multer({ storage, fileFilter, limits: { fileSize: MAX_SIZE, files: MAX_FILE_COUNT } }).array('files', MAX_FILE_COUNT);

// Video akışı görsel akışından ayrı: kendi tip listesi ve boyut sınırı var.
const videoFileFilter = (_req, file, cb) => {
  if (!ALLOWED_VIDEO_TYPES.includes(file.mimetype)) {
    const error = new Error('Sadece MP4, WebM, OGG ve QuickTime video dosyaları yüklenebilir');
    error.statusCode = 400;
    return cb(error);
  }
  cb(null, true);
};

const uploadVideo = multer({ storage, fileFilter: videoFileFilter, limits: { fileSize: MAX_VIDEO_SIZE } }).single('file');

module.exports = {
  uploadSingle,
  uploadMultiple,
  uploadVideo,
  UPLOAD_DEST,
  ALLOWED_TYPES,
  ALLOWED_VIDEO_TYPES,
  MAX_SIZE,
  MAX_VIDEO_SIZE,
};
