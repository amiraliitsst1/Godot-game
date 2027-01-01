# آرشیو ماشین‌های قدیمی لایی‌کشی

هفت ماشین قدیمی (مدل‌های FBX) از گاراژ، فهرست انتخاب و بازی حذف شده‌اند و
دیگر نمایش داده نمی‌شوند و قابل انتخاب نیستند. گاراژ و ترافیک فقط از ۲۲
خودروی جدید GLB در `assets/models/cars23/` استفاده می‌کنند.

**هیچ فایلی حذف نشده است.** مدل‌ها، تکسچرها، متریال‌ها و داشبوردهای ماشین‌های
قدیمی سر جایشان مانده‌اند و در این فایل فهرست شده‌اند.

## چرا فایل‌ها جابه‌جا نشدند؟

جابه‌جایی فیزیکی به پوشهٔ آرشیو، ارجاع‌های موجود را می‌شکست:

- `scripts/car/car_materials.gd` و `scripts/car/traffic_materials.gd` تکسچرهای
  قدیمی را با مسیر دقیق `preload` می‌کنند (متریال‌های تنظیم‌شدهٔ دنا و ترافیک
  قدیمی، از جمله داشبورد و پلاک‌ها).
- کد خفتهٔ پلیس (`scripts/traffic/police_chase.gd` و
  `scripts/traffic/police_car_kit.gd`) هنوز به مدل سمند پلیس ارجاع می‌دهد تا
  اگر پلیس روزی برگشت، بدون بازنویسی کار کند.
- فایل‌های `.import` کنار هر مدل، مسیر منبع را در خودشان نگه می‌دارند و
  جابه‌جایی مدل بدون ایمپورت دوباره در ادیتور، ایمپورت را خراب می‌کند.

پس آرشیو به‌صورت مستند انجام شده: ماشین‌ها از کاتالوگ
(`scripts/car/car_catalog.gd`) برداشته شده‌اند و این فایل نقشهٔ دقیق
فایل‌هایشان است. اگر روزی خواستی برگردند، کافی است ورودی‌شان به کاتالوگ
اضافه شود.

## ماشین‌های آرشیوشده و جایگزینشان در ذخیرهٔ قدیمی

اگر ذخیرهٔ کاربر یکی از این ماشین‌ها را انتخاب کرده باشد، بازی خودکار با
جایگزین جدیدش شروع می‌شود (`CarCatalog.ARCHIVED_IDS`) و کرش نمی‌کند:

| شناسهٔ قدیمی | ماشین | جایگزین جدید |
|---|---|---|
| `dena` | دنا پلاس (FBX) | `dena-plus-new` دنا پلاس جدید |
| `405` | پژو ۴۰۵ | `405glx` پژو ۴۰۵ GLX |
| `pride` | پراید ۱۳۲ | `pride132-new` پراید ۱۳۲ جدید |
| `206` | پژو ۲۰۶ | `206xs` پژو ۲۰۶ XS |
| `l90` | تندر ۹۰ | `tondar90` تندر ۹۰ جدید |
| `nasim` | سایپا نسیم | `pride-saba` پراید صبا |
| `zamyad` | زامیاد (نیسان آبی هم همین مدل بود) | `arisun` آریسان |

## مدل‌ها و تکسچرها کجا هستند؟

### دنا پلاس قدیمی (`dena`)
- مدل: `assets/models/car/dena-shop.FBX` (+ `.import`)
- تکسچرهای کنار مدل: `assets/models/car/dena-shop_0.png` تا `dena-shop_3.png`،
  `assets/models/car/Pars_Tire.jpg`، `body-textest1.jpg`، `body-uvmap.jpg`
- تکسچرهای داخل مدل: `assets/models/car/dena-shop.fbm/` شامل `Dena.jpg`
  (اطلس چراغ‌ها و داشبورد)، `Dena_Grills.png`، `Dena_Grills_Normal.png`،
  `Pars_Tire.jpg`
- متریال تنظیم‌شده: `scripts/car/car_materials.gd`
- چراغ‌های جزئی دنا: `scripts/car/dena_lights.gd`،
  `scripts/car/dena_lights_base.gd`، `scripts/car/dena_lights_mesh.gd`
- ایمپورت: `scripts/car/dena_import.gd`

### پراید ۱۳۲ قدیمی (`pride`)
- مدل: `assets/models/traffic/132.FBX`
- تکسچرها: `assets/models/traffic/132.fbm/` (`pride132_atlas1.jpg` داشبورد و
  بدنه، `logo.png`، `pelakbozorg.jpg` پلاک، `wheel.png`) و
  `assets/models/traffic/132_0.png` تا `132_3.png`

### پژو ۲۰۶ قدیمی (`206`)
- مدل: `assets/models/traffic/206h.FBX`
- تکسچرها: `assets/models/traffic/206h.fbm/` (`206-lamp.jpg`،
  `frontlamp.jpg`، `AGSPelak2.jpg` پلاک، `peugeot logo.jpg`، `wheel.png`) و
  `assets/models/traffic/206h_0.png` تا `206h_4.png`

### پژو ۴۰۵ قدیمی (`405`)
- مدل: `assets/models/traffic/405slx.FBX`
- تکسچرها: `assets/models/traffic/405slx.fbm/` (`fl.jpg`، `bl.jpg`،
  `extra.png`، `logo.jpg`، `AGSPelak2.jpg` پلاک، `tire.jpg`) و
  `assets/models/traffic/405slx_0.png` تا `405slx_5.png`

### تندر ۹۰ قدیمی (`l90`)
- مدل: `assets/models/traffic/L90.FBX`
- تکسچرها: `assets/models/traffic/L90.fbm/` (`tex1.png` داشبورد و بدنه،
  `tire.jpg`، `wheel.png`) و `assets/models/traffic/L90_0.png` تا `L90_2.png`

### سایپا نسیم (`nasim`)
- مدل: `assets/models/traffic/saipa nasim.FBX`
- تکسچرها: `assets/models/traffic/saipa nasim.fbm/` (`Frontlight.jpg`،
  `backlight.jpg`، `pelakbozorg.jpg` پلاک، `rim.jpg`، `wheel.png`) و
  `assets/models/traffic/saipa nasim_0.png` تا `saipa nasim_4.png`

### زامیاد (`zamyad`) و نیسان آبی
- مدل: `assets/models/traffic/zamyad.FBX` (نیسان آبی هم همین مدل با رنگ آبی بود)
- تکسچرها: `assets/models/traffic/zamyad.fbm/` (`bodycolor2.jpg` بدنه و
  داشبورد، `bodycolor2_NRM.jpg`، `Patrol2.jpg`، `vehiclelights128.png`،
  `wheel.png`) و `assets/models/traffic/zamyad_0.png` تا `zamyad_4.png`

### سمند پلیس (خفته، پلیس در بازی نیست)
- مدل: `assets/models/traffic/samand.glb`
- تکسچرها: `assets/models/traffic/samand_police_body.png`،
  `assets/models/traffic/samand_samand_0.png`
- کد: `scripts/traffic/police_chase.gd`، `scripts/traffic/police_car_kit.gd`

### متریال و ایمپورت مشترک ماشین‌های قدیمی
- متریال‌های تنظیم‌شدهٔ ترافیک قدیمی (بدنه، شیشه، چراغ، پلاک، رینگ، داشبورد):
  `scripts/car/traffic_materials.gd`
- ایمپورت مدل‌های ترافیک: `scripts/car/traffic_import.gd`
- آرشیوهای منبع اصلی در ریشهٔ پروژه: `irancar.zip` و `dena-3.zip`

### پژو ۲۰۶ XS اروپایی سه‌در (جایگزین‌شده در ۲۰۲۷-۰۱-۰۱)
- مدل: `assets/models/cars23/peugeot-206-xs.fbx` (+ `.import` و
  `peugeot-206-xs.fbx.txt.1/.2` و تکسچرهای `peugeot-206-xs_*.png`)
- این مدل سه‌در اروپایی بود و نوشتهٔ XS داشت؛ امیرعلی مدل پنج‌در ایرانی
  (`assets/models/cars23/peugeot-206.fbx`) را جای آن گذاشت. فایل‌های مدل
  قبلی حذف نشده‌اند و همین‌جا آرشیو می‌مانند؛ دیگر در گاراژ و ترافیک
  استفاده نمی‌شود.
