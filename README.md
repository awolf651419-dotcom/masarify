# مصاريفي (Masarify)

تطبيق أندرويد عربي (RTL) يعمل **بدون إنترنت** لتسجيل المصروفات اليومية وإدارتها بسهولة باستخدام **Flutter** و **SQLite (`sqflite`)** و **Provider**.

## المميزات الرئيسية
- **تسجيل المصروفات اليومية** مع حفظ الوصف، التاريخ والوقت، الملاحظات، والقسم.
- **آلة حاسبة مدمجة** داخل شاشة تسجيل المصروف لحساب مجموع عدة مصاريف في عملية واحدة (مثلاً `25 + 15 + 10 = 50`) مع حفظ المعادلة وعرضها في القائمة.
- **أقسام جاهزة وقابلة للتوسعة**: `مواصلات`، `أكل`، `باقة`، `خدمات`، `أمي`، `أخي`، `مصروف`، `حصالة`، `أخرى` — مع إمكانية إضافة أقسام جديدة وتخصيص الأيقونة واللون، أو أرشفة الأقسام ونقل مصروفاتها بأمان عند الحذف.
- **بحث ذكي بالعربية** (يوحد `أ/إ/آ` إلى `ا`، `ة` إلى `ه`، `ى` إلى `ي`، ويتجاهل التشكيل، ويدعم الأرقام الهندية `٠-٩`).
- **فلاتر وترتيب متقدم**: حسب الأقسام المتعددة، نطاق المبلغ، نطاق تاريخ مخصص، والترتيب (الأحدث / الأقدم / الأعلى / الأقل).
- **عرض الفترات**: `يومي` | `أسبوعي` | `شهري` | `سنوي` مع التنقل السلس بين الفترات.
- **تحديد يوم بداية الشهر** من الإعدادات (1–31) مع معالجة تلقائية للشهور الأقصر مثل فبراير.
- **الوضع الداكن والفاتح (Dark / Light / System)** مع زر تبديل سريع من الشريط العلوي.
- **تقارير ورسوم بيانية**: رسم دائري (Donut Chart) لتوزيع الأقسام ومخطط أعمدة لتتبع المصروفات خلال الفترة.
- **نسخ احتياطي واستعادة** بصيغة JSON عبر الحافظة.

## معمارية المشروع

```text
lib/
├── main.dart                     # نقطة التشغيل وربط مستودعات SQLite و SharedPreferences
├── app.dart                      # إعداد Providers واللغة العربية RTL والثيم
├── core/
│   ├── constants/
│   │   └── category_presets.dart # كتالوج الأيقونات الآمن لـ tree-shaking والألوان والأقسام الافتراضية
│   ├── theme/
│   │   └── app_theme.dart        # ثيم Material 3 الفاتح والداكن وخط Cairo
│   └── utils/
│       ├── arabic_normalizer.dart      # توحيد النص العربي والأرقام للبحث
│       ├── calculator_engine.dart      # محرك الآلة الحاسبة وأولويات العمليات
│       ├── currency_formatter.dart     # تنسيق المبالغ والعملة
│       └── date_period_calculator.dart # حساب الفترات نصف المفتوحة [start, end)
├── data/
│   ├── database/
│   │   └── app_database.dart     # قاعدة بيانات SQLite والترحيل (migrations)
│   ├── models/                   # نماذج البيانات (Category, Expense, Filter, Settings, Period)
│   └── repositories/             # العقود (Interfaces) + تطبيقات SQLite/SharedPrefs + InMemory للاختبارات
├── state/
│   ├── settings_provider.dart    # إدارة الثيم وبداية الشهر والأسبوع والعملة
│   ├── categories_provider.dart  # إدارة الأقسام وعدد مصروفات كل قسم
│   └── expenses_provider.dart    # إدارة المصروفات والفترات والفلاتر والتحليلات والنسخ الاحتياطي
└── presentation/
    ├── screens/                  # الشاشات (AppShell, Home, AddEditExpense, Reports, Categories, Settings)
    └── widgets/                  # المكونات (PeriodHeader, CalculatorPad, ExpenseListTile, Charts, Sheets)
```

## كيفية تطوير المشروع وإضافة ميزات جديدة

### 1. إضافة أيقونة جديدة للأقسام
افتح `lib/core/constants/category_presets.dart` وأضف مفتاحاً نصياً مرتبطاً بثابت `const Icons.*` داخل `iconCatalog`.
> مهم: لا تخزن `codePoint` رقمياً لبناء `IconData` ديناميكياً حتى لا يتأثر `tree-shaking` عند بناء نسخة release APK.

### 2. تعديل قاعدة البيانات (Schema Migration)
عند إضافة عمود أو جدول جديد في `lib/data/database/app_database.dart`:
1. ارفع قيمة `AppDatabase.schemaVersion` (مثلاً من `1` إلى `2`).
2. أضف كود الترقية داخل `_onUpgrade` (مثلاً `if (oldVersion < 2) { ... }`).
3. حدّث الموديل والـ repository والنسخ الاحتياطي (`toJson` / `fromJson`).
4. أضف اختباراً في `test/sqlite_repository_test.dart`.

### 3. إضافة شاشة أو تبويب جديد
أنشئ الشاشة داخل `lib/presentation/screens/` وأضفها إلى `AppShell` في `lib/presentation/screens/app_shell.dart`.

## أوامر التطوير والبناء

```bash
# تحليل الكود
flutter analyze

# تشغيل الاختبارات
flutter test

# بناء نسخة Release APK موحدة
flutter build apk --release

# بناء نسخ أخف حسب المعمارية (اختياري)
flutter build apk --split-per-abi --release
```

### ملاحظة حول التوقيع (Release Signing)
تم إعداد توقيع ثابت عبر `android/key.properties` و `android/keystores/masarify-release.jks` (مضافان إلى `.gitignore` حتى لا يُرفعا على Git).
- **احتفظ بنسخة احتياطية من ملف الـ Keystore و `key.properties`** — استخدام نفس المفتاح هو ما يسمح بتثبيت كل التحديثات المستقبلية فوق النسخة القديمة مع **الحفاظ على كل بياناتك ومصروفاتك**.

## التحديث التلقائي من داخل التطبيق (In-App APK Updater)

يدعم التطبيق مجاناً طريقتين للتحقق من التحديثات من **الإعدادات ← تحديثات التطبيق (OTA)**:

1. **ملف `version.json` مباشر** (مثال موجود في جذر المشروع):
```json
{
  "versionCode": 3,
  "versionName": "1.2.0",
  "arm64ApkUrl": "https://github.com/awolf651419-dotcom/masarify/releases/download/v1.2.0/masarify-v1.2.0-arm64.apk",
  "universalApkUrl": "https://github.com/awolf651419-dotcom/masarify/releases/download/v1.2.0/masarify-v1.2.0.apk",
  "arm64Sha256": "<sha256>",
  "sha256": "<sha256>",
  "releaseNotes": "ملخص الميزات والتحسينات الجديدة",
  "mandatory": false
}
```
2. **GitHub Releases API مباشرة (مضبوط افتراضياً داخل التطبيق):**
```text
https://api.github.com/repos/awolf651419-dotcom/masarify/releases/latest
```
يتم تلقائياً اختيار ملف `arm64` للهواتف الحديثة، التحقق من ترويسة ملف الـ APK وبصمة `SHA-256` (عند وجودها)، وطلب صلاحية التثبيت من أندرويد ثم تشغيل مثبّت النظام بضغطة واحدة.

### خطوات إصدار تحديث جديد (`v1.2.0+3`)
1. ارفع رقم الإصدار في `pubspec.yaml` (مثلاً من `1.1.0+2` إلى `1.2.0+3`).
2. ابنِ النسخ الموقّعة بنفس الـ Keystore:
   ```bash
   flutter build apk --split-per-abi --release
   flutter build apk --release
   ```
3. ارفع ملفات الـ APK على GitHub Release أو رابط مباشر، وحدّث `version.json` (بالروابط وبصمات `sha256sum`) ليظهر التحديث تلقائياً داخل التطبيق.

