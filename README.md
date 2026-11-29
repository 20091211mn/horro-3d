# المناوبة الأخيرة (horro-3d)

لعبة رعب ثلاثية الأبعاد بمنظور الشخص الأول، مصنوعة بـ **Godot 4.7.2**.
تستيقظ في الغرفة ١٣ داخل مستشفى مهجور. اجمع ثلاثة فيوزات، أعد الكهرباء، واهرب قبل أن يمسك بك.

| | |
|---|---|
| ![](docs/screenshots/ward.jpg) | ![](docs/screenshots/office.jpg) |
| ![](docs/screenshots/monster_close.jpg) | ![](docs/screenshots/corridor.jpg) |
| ![](docs/screenshots/exit.jpg) | ![](docs/screenshots/touch.jpg) |

> اللقطات من محرك اللعبة بوضع Forward+ (جودة عالية) على معالج رسوم برمجي.
> نسخة أندرويد تستخدم وضع Mobile، وهو أبسط: بلا ضباب حجمي ولا انعكاسات SSR.

## التنزيل

بعد نجاح البناء (تبويب **Actions**) تجد الملفات في صفحة **Releases**:
- `NightShift.apk` لأندرويد (هواتف arm64). اسمح بالتثبيت من مصادر غير معروفة.
- `NightShift-Windows.zip` للحاسوب، وفيه الرسوم الكاملة.

ملف APK موقّع بمفتاح تجريبي جديد في كل بناء، لذلك احذف النسخة القديمة قبل تثبيت نسخة أحدث.
إذا كانت اللعبة بطيئة: غيّر «جودة الرسوم» إلى «منخفضة» من القائمة.

## التحكم

| الفعل | الحاسوب | الهاتف |
|---|---|---|
| المشي | WASD | الإبهام الأيسر |
| النظر | الفأرة | السحب بالإبهام الأيمن |
| الجري | Shift | زر «جري» |
| التفاعل | E أو زر الفأرة | زر «استخدام» |
| المصباح | F | زر «ضوء» |
| الإيقاف | Esc | II |

**نصائح:** الجري يُحدث صوتاً يسمعه. ضوء المصباح يجعله يراك من مسافة أبعد. اختبئ في الخزائن.

## بنية المشروع

- `scripts/` اللعبة: المبنى `level.gd`، الأثاث `props.gd`، اللاعب `player.gd`، الوحش `monster.gd`.
- `shaders/` جلد الوحش وتأثير الصورة السينمائي.
- `tools/` سكربتات بايثون تولّد **كل** الخامات والأصوات ومجسم الوحش، دون أصول خارجية.
  الخط DejaVu Sans ورخصته في `assets/fonts/`.
- `tests/` لاعب آلي، واختبار اللمس، ومصوّر اللقطات.

```sh
godot --path .                                    # تشغيل
godot --headless --path . -- --run=bot            # اختبار اللعب الكامل
godot --headless --path . -- --run=touch_test --touch
./tests/shoot.sh godot /tmp/shots                 # لقطات (Linux + xvfb + Vulkan)
pip install numpy scipy pillow scikit-image && python tools/gen_textures.py   # ثم gen_audio.py و gen_creature.py
```
