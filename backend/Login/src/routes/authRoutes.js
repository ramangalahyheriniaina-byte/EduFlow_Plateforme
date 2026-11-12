const express = require('express');
const router = express.Router();
const authController = require('../controllers/authController');
const { authenticateToken, authorizeRole } = require('../middleware/authMiddleware');

// Routes publiques d'authentification
router.post('/login', authController.login);
router.post('/register', authController.register);
router.post('/forgot-password', authController.forgotPassword);
router.post('/reset-password', authController.resetPassword);
router.post('/verify', authController.verifyToken);
router.post('/logout', authController.logout);

// Recherche de comptes (ex: retrouver le compte d'un professeur) : admin uniquement
router.get(
  '/users/search',
  authenticateToken,
  authorizeRole('admin'),
  authController.searchUsers
);

module.exports = router;