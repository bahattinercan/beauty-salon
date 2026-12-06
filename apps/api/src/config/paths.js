const fs = require('fs');
const path = require('path');

const API_ROOT = path.resolve(__dirname, '../..');
const UPLOAD_DEST = path.resolve(API_ROOT, process.env.UPLOAD_DEST || './uploads');
const UPLOAD_URL_PREFIX = '/uploads';

fs.mkdirSync(UPLOAD_DEST, { recursive: true });

module.exports = { UPLOAD_DEST, UPLOAD_URL_PREFIX };
