/* ==========================================================================
   App settings — the ONLY file you need to edit before going live.
   إعدادات التطبيق — ده الملف الوحيد اللي محتاج تعدّله قبل التشغيل.

   Leave SUPABASE_URL or SUPABASE_KEY empty  →  the app runs in DEMO mode
   (fake members, data saved only in this browser). Fill both → LIVE mode.
   لو سبت SUPABASE_URL أو SUPABASE_KEY فاضيين، التطبيق هيشتغل كتجربة
   (أعضاء وهميين، والبيانات بتتحفظ في المتصفح بس). املاهم الاتنين علشان يشتغل فعلي.
   ========================================================================== */
window.APP_CONFIG = {
  // Supabase → Project Settings → API (or "Connect") → Project URL
  SUPABASE_URL: '',

  // Supabase → Project Settings → API Keys → "Publishable key" (or the legacy "anon public" key).
  // This key is MEANT to be public. NEVER put the "secret" / "service_role" key here.
  // المفتاح ده معمول علشان يبقى ظاهر للناس. أوعى تحط هنا مفتاح secret أو service_role.
  SUPABASE_KEY: '',

  // Names shown in the app / اسم المنصة
  APP_NAME_AR: 'ساعة بساعة',
  APP_NAME_EN: 'Hour for Hour',

  // 'ar' or 'en' — first language for new visitors / اللغة الافتراضية
  DEFAULT_LANG: 'ar',

  // How members sign in. The first one is shown first.
  //   ['whatsapp', 'email']  → both (recommended once WhatsApp is set up)
  //   ['email']              → email only (use this until Twilio WhatsApp is ready — guide Step 3f)
  //   ['whatsapp']           → WhatsApp only
  // طريقة الدخول. ['email'] لحد ما تجهّز واتساب على Twilio، وبعدين ['whatsapp', 'email'].
  SIGN_IN_METHODS: ['whatsapp', 'email'],

  // Optional support contacts shown in Help / وسائل تواصل اختيارية تظهر في صفحة المساعدة
  SUPPORT_WHATSAPP: '',   // international format, digits only, e.g. '201001234567'
  SUPPORT_EMAIL: ''       // e.g. 'hello@yourdomain.com'
};
