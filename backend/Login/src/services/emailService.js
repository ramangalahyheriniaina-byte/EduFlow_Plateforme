const nodemailer = (() => {
  try {
    return require('nodemailer');
  } catch (error) {
    console.warn(
      '⚠️ nodemailer non installé (npm install). Les emails de réinitialisation seront affichés dans la console.'
    );
    return null;
  }
})();

const isSmtpConfigured = () =>
  Boolean(process.env.SMTP_HOST && (process.env.SMTP_USER || process.env.SMTP_FROM));

// Le nom est saisi par l'utilisateur à l'inscription : on l'échappe avant de
// l'insérer dans le corps HTML de l'email.
const escapeHtml = (valeur) =>
  String(valeur ?? '').replace(
    /[&<>"']/g,
    (caractere) =>
      ({
        '&': '&amp;',
        '<': '&lt;',
        '>': '&gt;',
        '"': '&quot;',
        "'": '&#39;',
      })[caractere]
  );

const createTransport = () => {
  const port = Number(process.env.SMTP_PORT || 587);

  return nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port,
    secure:
      String(process.env.SMTP_SECURE || '').toLowerCase() === 'true' || port === 465,
    auth: process.env.SMTP_USER
      ? {
          user: process.env.SMTP_USER,
          pass: process.env.SMTP_PASSWORD || process.env.SMTP_PASS,
        }
      : undefined,
  });
};

/**
 * Envoie le code de réinitialisation à l'adresse demandée.
 * @returns {Promise<{delivered: boolean, reason?: string}>}
 */
const sendPasswordResetCode = async ({ to, name, code, expiresInMinutes }) => {
  const sujet = 'EduFlow - Réinitialisation de votre mot de passe';
  const texte = [
    `Bonjour ${name || ''},`,
    '',
    'Une réinitialisation de votre mot de passe EduFlow a été demandée.',
    `Votre code de vérification est : ${code}`,
    '',
    `Ce code est valable ${expiresInMinutes} minutes et ne peut être utilisé qu'une seule fois.`,
    "Si vous n'êtes pas à l'origine de cette demande, ignorez cet email : votre mot de passe reste inchangé.",
    '',
    "L'équipe EduFlow",
  ].join('\n');

  const nomAffiche = escapeHtml(name);

  const html = `
    <div style="font-family: Arial, sans-serif; color: #1a1f36; line-height: 1.6;">
      <h2 style="color: #2d7a8f;">Réinitialisation de votre mot de passe</h2>
      <p>Bonjour ${nomAffiche},</p>
      <p>Une réinitialisation de votre mot de passe EduFlow a été demandée.</p>
      <p>Votre code de vérification est :</p>
      <p style="font-size: 32px; font-weight: bold; letter-spacing: 8px; color: #2d7a8f;">${code}</p>
      <p>Ce code est valable ${expiresInMinutes} minutes et ne peut être utilisé qu'une seule fois.</p>
      <p>Si vous n'êtes pas à l'origine de cette demande, ignorez cet email : votre mot de passe reste inchangé.</p>
      <p>L'équipe EduFlow</p>
    </div>
  `;

  if (!nodemailer || !isSmtpConfigured()) {
    console.warn('⚠️ SMTP non configuré : envoi simulé du code de réinitialisation.');
    console.warn(`🔑 Code de réinitialisation pour ${to} : ${code}`);
    return { delivered: false, reason: 'smtp-not-configured' };
  }

  const transport = createTransport();
  await transport.sendMail({
    from: process.env.SMTP_FROM || process.env.SMTP_USER,
    to,
    subject: sujet,
    text: texte,
    html,
  });

  return { delivered: true };
};

module.exports = { sendPasswordResetCode, isSmtpConfigured };
