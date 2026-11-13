const crypto = require('crypto');
const db = require('../config/database');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { sendPasswordResetCode } = require('../services/emailService');

// Rôles acceptés par l'application (alignés sur le frontend Flutter).
const ROLES_AUTORISES = ['admin', 'prof', 'etudiant'];

// Anciens rôles de la base (teacher/student) : conservés pour compatibilité.
const ROLES_LEGACY = {
  teacher: 'prof',
  student: 'etudiant',
  professeur: 'prof',
  etudiant: 'etudiant',
  'étudiant': 'etudiant',
};

const RESET_CODE_TTL_MINUTES = 15;
const RESET_CODE_ATTEMPTS_MAX = 5;

const normaliserEmail = (valeur) => String(valeur || '').trim().toLowerCase();

const normaliserRole = (valeur) => {
  const role = String(valeur || '').trim().toLowerCase();
  return ROLES_LEGACY[role] || role;
};

const emailValide = (email) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);

const jetonJwt = (user) => {
  const secret = process.env.JWT_SECRET;

  if (!secret) {
    const error = new Error(
      'JWT_SECRET est absent de la configuration du serveur. Ajoutez-le dans le fichier .env.'
    );
    error.statusCode = 500;
    throw error;
  }

  return jwt.sign(
    {
      id: user.id,
      email: user.email,
      name: user.full_name,
      role: normaliserRole(user.role),
    },
    secret,
    { expiresIn: process.env.JWT_EXPIRE || '24h' }
  );
};

const formaterUtilisateur = (user) => ({
  id: user.id,
  email: user.email,
  name: user.full_name,
  role: normaliserRole(user.role),
  // Photo de profil : « data URL » (data:image/jpeg;base64,...) ou null
  photo: user.photo || null,
});

const repondreErreur = (res, statusCode, message) =>
  res.status(statusCode).json({ success: false, message });

/**
 * POST /api/auth/login
 * Connexion avec l'email et le mot de passe réellement enregistrés.
 */
const login = async (req, res) => {
  try {
    const email = normaliserEmail(req.body.email);
    const password = String(req.body.password || '');

    if (!email || !password) {
      return repondreErreur(res, 400, 'Email et mot de passe requis');
    }

    if (!emailValide(email)) {
      return repondreErreur(res, 400, "Format d'email invalide");
    }

    const result = await db.query(
      `SELECT id, email, full_name, role, password_hash, photo
         FROM users
        WHERE LOWER(email) = $1 AND is_active = true`,
      [email]
    );

    if (result.rows.length === 0) {
      return repondreErreur(res, 401, 'Email ou mot de passe incorrect');
    }

    const user = result.rows[0];

    // Les anciens comptes "temp" n'ont pas de mot de passe utilisable :
    // ils doivent passer par « Mot de passe oublié ».
    const hashValide = typeof user.password_hash === 'string' && user.password_hash.startsWith('$2');
    const isValidPassword = hashValide ? await bcrypt.compare(password, user.password_hash) : false;

    if (!isValidPassword) {
      return repondreErreur(res, 401, 'Email ou mot de passe incorrect');
    }

    const token = jetonJwt(user);

    await db.query('UPDATE users SET last_login = CURRENT_TIMESTAMP WHERE id = $1', [user.id]);

    return res.json({
      success: true,
      token,
      user: formaterUtilisateur(user),
    });
  } catch (error) {
    console.error('🔥 Erreur login:', error);
    return repondreErreur(
      res,
      error.statusCode || 500,
      error.statusCode ? error.message : 'Erreur serveur'
    );
  }
};

/**
 * POST /api/auth/register
 * Création d'un compte : email unique, mot de passe hashé, rôle choisi par l'utilisateur.
 */
const register = async (req, res) => {
  try {
    const email = normaliserEmail(req.body.email);
    const password = String(req.body.password || '');
    const fullName = String(req.body.full_name || req.body.fullName || '').trim();
    const role = normaliserRole(req.body.role);

    if (!email || !password || !fullName || !role) {
      return repondreErreur(res, 400, 'Tous les champs sont requis');
    }

    if (!emailValide(email)) {
      return repondreErreur(res, 400, "Format d'email invalide");
    }

    if (password.length < 8) {
      return repondreErreur(res, 400, 'Le mot de passe doit contenir au moins 8 caractères');
    }

    if (!ROLES_AUTORISES.includes(role)) {
      return repondreErreur(
        res,
        400,
        `Rôle invalide. Valeurs acceptées : ${ROLES_AUTORISES.join(', ')}`
      );
    }

    const existingUser = await db.query('SELECT id FROM users WHERE LOWER(email) = $1', [email]);

    if (existingUser.rows.length > 0) {
      return repondreErreur(res, 409, 'Cet email est déjà utilisé');
    }

    const passwordHash = await bcrypt.hash(password, 10);

    const result = await db.query(
      `INSERT INTO users (email, password_hash, full_name, role)
       VALUES ($1, $2, $3, $4)
       RETURNING id, email, full_name, role`,
      [email, passwordHash, fullName, role]
    );

    const newUser = result.rows[0];
    const token = jetonJwt(newUser);

    return res.status(201).json({
      success: true,
      token,
      user: formaterUtilisateur(newUser),
    });
  } catch (error) {
    // Violation de la contrainte UNIQUE sur l'email (course entre deux requêtes).
    if (error.code === '23505') {
      return repondreErreur(res, 409, 'Cet email est déjà utilisé');
    }

    console.error('🔥 Erreur register:', error);
    return repondreErreur(
      res,
      error.statusCode || 500,
      error.statusCode ? error.message : 'Erreur serveur'
    );
  }
};

/**
 * POST /api/auth/forgot-password
 * Vérifie que l'email correspond à un compte actif puis envoie un code à cet email.
 */
const forgotPassword = async (req, res) => {
  let resetId = null;

  try {
    const email = normaliserEmail(req.body.email);

    if (!email) {
      return repondreErreur(res, 400, 'Email requis');
    }

    if (!emailValide(email)) {
      return repondreErreur(res, 400, "Format d'email invalide");
    }

    const result = await db.query(
      `SELECT id, email, full_name
         FROM users
        WHERE LOWER(email) = $1 AND is_active = true`,
      [email]
    );

    if (result.rows.length === 0) {
      return repondreErreur(res, 404, "Aucun compte actif n'est associé à cet email");
    }

    const user = result.rows[0];

    // Code à 6 chiffres, stocké uniquement sous forme hashée.
    const code = crypto.randomInt(100000, 1000000).toString();
    const codeHash = await bcrypt.hash(code, 10);
    const expiresAt = new Date(Date.now() + RESET_CODE_TTL_MINUTES * 60 * 1000);

    // Un seul code actif par utilisateur.
    await db.query(
      'UPDATE password_reset_codes SET used = TRUE WHERE user_id = $1 AND used = FALSE',
      [user.id]
    );

    const insert = await db.query(
      `INSERT INTO password_reset_codes (user_id, code_hash, expires_at)
       VALUES ($1, $2, $3)
       RETURNING id`,
      [user.id, codeHash, expiresAt]
    );
    resetId = insert.rows[0].id;

    let envoi;
    try {
      envoi = await sendPasswordResetCode({
        to: user.email,
        name: user.full_name,
        code,
        expiresInMinutes: RESET_CODE_TTL_MINUTES,
      });
    } catch (emailError) {
      console.error('🔥 Erreur envoi email de réinitialisation:', emailError);
      await db.query('DELETE FROM password_reset_codes WHERE id = $1', [resetId]);
      return repondreErreur(
        res,
        502,
        "Impossible d'envoyer le code par email. Contactez l'administrateur."
      );
    }

    const devCode =
      !envoi.delivered && process.env.NODE_ENV !== 'production' ? code : undefined;

    if (devCode) {
      console.warn(
        '⚠️ Mode développement : le code est renvoyé dans la réponse car SMTP n’est pas configuré.'
      );
    }

    return res.json({
      success: true,
      message: `Un code de vérification a été envoyé à ${user.email}.`,
      expires_in_minutes: RESET_CODE_TTL_MINUTES,
      email_delivered: envoi.delivered,
      ...(devCode ? { dev_code: devCode } : {}),
    });
  } catch (error) {
    console.error('🔥 Erreur forgotPassword:', error);

    if (resetId) {
      try {
        await db.query('DELETE FROM password_reset_codes WHERE id = $1', [resetId]);
      } catch (_) {
        // Nettoyage best-effort.
      }
    }

    return repondreErreur(
      res,
      error.statusCode || 500,
      error.statusCode ? error.message : 'Erreur serveur'
    );
  }
};

/**
 * POST /api/auth/reset-password
 * Vérifie le code reçu par email puis remplace le mot de passe.
 */
const resetPassword = async (req, res) => {
  try {
    const email = normaliserEmail(req.body.email);
    const code = String(req.body.code || '').trim();
    const newPassword = String(req.body.new_password || req.body.newPassword || '');

    if (!email || !code || !newPassword) {
      return repondreErreur(res, 400, 'Email, code et nouveau mot de passe requis');
    }

    if (!emailValide(email)) {
      return repondreErreur(res, 400, "Format d'email invalide");
    }

    if (!/^\d{6}$/.test(code)) {
      return repondreErreur(res, 400, 'Le code doit contenir 6 chiffres');
    }

    if (newPassword.length < 8) {
      return repondreErreur(res, 400, 'Le mot de passe doit contenir au moins 8 caractères');
    }

    const result = await db.query(
      `SELECT pr.id AS reset_id, pr.code_hash, pr.attempts, u.id AS user_id
         FROM password_reset_codes pr
         JOIN users u ON u.id = pr.user_id
        WHERE LOWER(u.email) = $1
          AND u.is_active = true
          AND pr.used = FALSE
          AND pr.expires_at > CURRENT_TIMESTAMP
        ORDER BY pr.created_at DESC
        LIMIT 1`,
      [email]
    );

    if (result.rows.length === 0) {
      return repondreErreur(res, 400, 'Code invalide ou expiré. Demandez un nouveau code.');
    }

    const reset = result.rows[0];

    if (reset.attempts >= RESET_CODE_ATTEMPTS_MAX) {
      await db.query('UPDATE password_reset_codes SET used = TRUE WHERE id = $1', [reset.reset_id]);
      return repondreErreur(res, 400, 'Trop de tentatives. Demandez un nouveau code.');
    }

    const codeValide = await bcrypt.compare(code, reset.code_hash);

    if (!codeValide) {
      await db.query(
        'UPDATE password_reset_codes SET attempts = attempts + 1 WHERE id = $1',
        [reset.reset_id]
      );
      return repondreErreur(res, 400, 'Code invalide ou expiré. Demandez un nouveau code.');
    }

    const passwordHash = await bcrypt.hash(newPassword, 10);

    await db.query(
      'UPDATE users SET password_hash = $1, updated_at = CURRENT_TIMESTAMP WHERE id = $2',
      [passwordHash, reset.user_id]
    );

    await db.query(
      'UPDATE password_reset_codes SET used = TRUE WHERE user_id = $1 AND used = FALSE',
      [reset.user_id]
    );

    return res.json({
      success: true,
      message: 'Mot de passe réinitialisé. Vous pouvez maintenant vous connecter.',
    });
  } catch (error) {
    console.error('🔥 Erreur resetPassword:', error);
    return repondreErreur(
      res,
      error.statusCode || 500,
      error.statusCode ? error.message : 'Erreur serveur'
    );
  }
};

const logout = (req, res) => {
  res.json({
    success: true,
    message: 'Déconnexion réussie',
  });
};

const verifyToken = async (req, res) => {
  try {
    const token = req.headers.authorization?.split(' ')[1];

    if (!token) {
      return repondreErreur(res, 401, 'Token manquant');
    }

    if (!process.env.JWT_SECRET) {
      return repondreErreur(res, 500, 'Configuration serveur incomplète (JWT_SECRET)');
    }

    const decoded = jwt.verify(token, process.env.JWT_SECRET);

    const userResult = await db.query(
      'SELECT id, email, full_name, role, photo FROM users WHERE id = $1 AND is_active = true',
      [decoded.id]
    );

    if (userResult.rows.length === 0) {
      return repondreErreur(res, 401, 'Utilisateur non trouvé');
    }

    return res.json({
      success: true,
      user: formaterUtilisateur(userResult.rows[0]),
    });
  } catch (error) {
    return repondreErreur(res, 401, 'Token invalide');
  }
};

/**
 * Recherche de comptes utilisateurs (réservé à l'admin, voir authRoutes).
 * Sert à l'ajout d'un professeur : l'admin tape un nom ou un email et
 * retrouve le compte créé par le professeur lors de son inscription.
 *   GET /api/auth/users/search?q=rako&role=prof
 */
const searchUsers = async (req, res) => {
  try {
    const q = String(req.query.q || '').trim();
    const role = normaliserRole(req.query.role || 'prof');

    if (q.length < 2) {
      return res.json({ success: true, users: [] });
    }

    // Échappe % et _ pour que la saisie ne soit jamais interprétée comme un motif
    const motif = `%${q.replace(/[\\%_]/g, (c) => '\\' + c)}%`;

    const result = await db.query(
      `SELECT id, email, full_name, role, photo
         FROM users
        WHERE is_active = true
          AND role = $1
          AND (full_name ILIKE $2 OR email ILIKE $2)
        ORDER BY full_name ASC
        LIMIT 10`,
      [role, motif]
    );

    return res.json({
      success: true,
      users: result.rows.map(formaterUtilisateur),
    });
  } catch (error) {
    console.error('Erreur searchUsers:', error);
    return repondreErreur(res, 500, 'Erreur lors de la recherche des comptes');
  }
};

// ---------------------------------------------------------------- Photo de profil
// La photo est redimensionnée (256 x 256) par l'application avant l'envoi :
// elle pèse quelques dizaines de Ko et est stockée directement en base.
const FORMAT_PHOTO = /^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/]+=*$/;
const TAILLE_MAX_PHOTO = 400000; // caractères (~300 Ko)

/**
 * GET /api/auth/me — le compte connecté (avec sa photo)
 */
const getMe = async (req, res) => {
  try {
    const result = await db.query(
      'SELECT id, email, full_name, role, photo FROM users WHERE id = $1 AND is_active = true',
      [req.user.id]
    );

    if (result.rows.length === 0) {
      return repondreErreur(res, 404, 'Utilisateur non trouvé');
    }

    return res.json({ success: true, user: formaterUtilisateur(result.rows[0]) });
  } catch (error) {
    console.error('Erreur getMe:', error);
    return repondreErreur(res, 500, 'Erreur lors de la lecture du profil');
  }
};

/**
 * PUT /api/auth/me/photo — enregistre la photo du compte connecté
 * Corps : { "photo": "data:image/jpeg;base64,..." }
 */
const updatePhoto = async (req, res) => {
  try {
    const photo = req.body && req.body.photo;

    if (typeof photo !== 'string' || photo.length === 0) {
      return repondreErreur(res, 400, 'Photo manquante');
    }
    if (photo.length > TAILLE_MAX_PHOTO) {
      return repondreErreur(res, 413, 'Photo trop lourde (300 Ko maximum)');
    }
    if (!FORMAT_PHOTO.test(photo)) {
      return repondreErreur(res, 400, 'Format de photo invalide (JPEG, PNG ou WebP)');
    }

    const result = await db.query(
      `UPDATE users
          SET photo = $1, updated_at = CURRENT_TIMESTAMP
        WHERE id = $2 AND is_active = true
        RETURNING id, email, full_name, role, photo`,
      [photo, req.user.id]
    );

    if (result.rows.length === 0) {
      return repondreErreur(res, 404, 'Utilisateur non trouvé');
    }

    return res.json({ success: true, user: formaterUtilisateur(result.rows[0]) });
  } catch (error) {
    console.error('Erreur updatePhoto:', error);
    return repondreErreur(res, 500, "Erreur lors de l'enregistrement de la photo");
  }
};

/**
 * DELETE /api/auth/me/photo — supprime la photo du compte connecté
 */
const deletePhoto = async (req, res) => {
  try {
    const result = await db.query(
      `UPDATE users
          SET photo = NULL, updated_at = CURRENT_TIMESTAMP
        WHERE id = $1 AND is_active = true
        RETURNING id, email, full_name, role, photo`,
      [req.user.id]
    );

    if (result.rows.length === 0) {
      return repondreErreur(res, 404, 'Utilisateur non trouvé');
    }

    return res.json({ success: true, user: formaterUtilisateur(result.rows[0]) });
  } catch (error) {
    console.error('Erreur deletePhoto:', error);
    return repondreErreur(res, 500, 'Erreur lors de la suppression de la photo');
  }
};

/**
 * GET /api/auth/users/photos?emails=a@x.com,b@y.com — admin uniquement
 * Photos des comptes PROFESSEUR correspondant à ces emails (affichage dans la
 * liste des professeurs). Réponse : { photos: { "a@x.com": "data:image/..." } }
 */
const getPhotosProfs = async (req, res) => {
  try {
    const emails = String(req.query.emails || '')
      .split(',')
      .map((e) => e.trim().toLowerCase())
      .filter(Boolean)
      .slice(0, 300);

    if (emails.length === 0) {
      return res.json({ success: true, photos: {} });
    }

    const result = await db.query(
      `SELECT LOWER(email) AS email, photo
         FROM users
        WHERE is_active = true
          AND role = 'prof'
          AND photo IS NOT NULL
          AND LOWER(email) = ANY($1::text[])`,
      [emails]
    );

    const photos = {};
    result.rows.forEach((ligne) => {
      photos[ligne.email] = ligne.photo;
    });

    return res.json({ success: true, photos });
  } catch (error) {
    console.error('Erreur getPhotosProfs:', error);
    return repondreErreur(res, 500, 'Erreur lors de la lecture des photos');
  }
};

module.exports = {
  login,
  register,
  forgotPassword,
  resetPassword,
  logout,
  verifyToken,
  searchUsers,
  getMe,
  updatePhoto,
  deletePhoto,
  getPhotosProfs,
};