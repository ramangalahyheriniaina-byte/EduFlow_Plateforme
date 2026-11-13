const express = require('express');
const cors = require('cors');
require('dotenv').config();

const authRoutes = require('./routes/authRoutes');

const app = express();
const PORT = process.env.PORT || 3000;

// Middleware CORS
// Origines autorisées : celles par défaut + celles de la variable CORS_ORIGINS
// (liste séparée par des virgules). Le frontend Docker (port 8081) passe en
// général par Nginx (même origine), mais on l'autorise aussi en accès direct.
const defaultOrigins = [
  'http://localhost:8081',
  'http://127.0.0.1:8081',
  'http://localhost:8080',
  'http://127.0.0.1:8080',
  'http://localhost:5555',
  'http://localhost:3000',
  'http://localhost:3001'
];
const extraOrigins = (process.env.CORS_ORIGINS || '')
  .split(',')
  .map((o) => o.trim())
  .filter(Boolean);
const allowedOrigins = [...new Set([...defaultOrigins, ...extraOrigins])];

const corsOptions = {
  origin: allowedOrigins,
  credentials: true,
  methods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization', 'Accept']
};
app.use(cors(corsOptions));

// Gérer les requêtes OPTIONS (préflight CORS)
app.options('*', cors(corsOptions));

// 1 Mo : la photo de profil (256 x 256, ~30 Ko) est envoyée en base64
app.use(express.json({ limit: '1mb' }));
app.use(express.urlencoded({ extended: true }));

// Logging des requêtes
app.use((req, res, next) => {
  console.log(`${new Date().toISOString()} - ${req.method} ${req.url}`);
  console.log(`Origin: ${req.headers.origin}`);
  console.log(`Headers: ${JSON.stringify(req.headers)}`);
  next();
});

// Routes
app.use('/api/auth', authRoutes);

// Route de test
app.get('/api/health', (req, res) => {
  res.json({ 
    success: true, 
    message: '🚀 API EduFlows en ligne!',
    timestamp: new Date().toISOString(),
    environment: process.env.NODE_ENV,
    allowedOrigins
  });
});

// Route 404
app.use('*', (req, res) => {
  res.status(404).json({
    success: false,
    message: 'Route non trouvée',
    path: req.originalUrl
  });
});

// Migration légère de la base : colonne « photo » de la table users
// (les bases déjà créées n'ont pas cette colonne).
const db = require('./config/database');

const migrerBase = async () => {
  try {
    await db.query('ALTER TABLE users ADD COLUMN IF NOT EXISTS photo TEXT');
    console.log('✅ Base prête (colonne photo de profil)');
  } catch (error) {
    console.error('❌ Migration de la base échouée:', error.message);
  }
};

// Démarrer le serveur (après la migration)
const demarrerServeur = () => app.listen(PORT, () => {
  console.log('='.repeat(50));
  console.log('🚀 SERVEUR EDUFLOWS BACKEND');
  console.log('='.repeat(50));
  console.log(`📡 Port: ${PORT}`);
  console.log(`🌍 Environnement: ${process.env.NODE_ENV}`);
  console.log(`🔗 Health check: http://localhost:${PORT}/api/health`);
  console.log(`🔐 Login: POST http://localhost:${PORT}/api/auth/login`);
  console.log(`🌐 CORS autorisé pour: ${allowedOrigins.join(', ')}`);
  console.log('='.repeat(50));
});

migrerBase().then(demarrerServeur);