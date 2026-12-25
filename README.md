# Cry Far 67

เกม FPS โลกเปิด + เอาตัวรอด บนมือถือ (พัฒนาด้วย Godot 4.8-stable + GDScript, เป้าหมาย arm64-v8a / Android 8.0 ขึ้นไป)

---

## วิธีดาวน์โหลดและติดตั้งไฟล์ `.apk` บนมือถือ (จาก GitHub Releases)

1. เปิดหน้า GitHub Repository นี้บนเบราว์เซอร์มือถือ แล้วแตะเมนู **Releases** (อยู่ด้านขวาหรือใต้รายการไฟล์)
2. เลือกเวอร์ชันล่าสุด (เช่น `v0.1-demo`)
3. เลื่อนลงไปที่หัวข้อ **Assets** แล้วแตะดาวน์โหลดไฟล์ `CryFar67-v0.1-demo-<เลขรัน>.apk`
4. เมื่อดาวน์โหลดเสร็จ แตะที่ไฟล์ `.apk` เพื่อติดตั้ง

### การอนุญาตติดตั้งแอปจากแหล่งอื่น (Unknown Sources)
หาก Android แจ้งเตือนว่าไม่อนุญาตให้ติดตั้งแอปจากเบราว์เซอร์หรือตัวจัดการไฟล์:
1. แตะปุ่ม **การตั้งค่า (Settings)** ในหน้าต่างแจ้งเตือน
2. เปิดสวิตช์ **อนุญาตจากแหล่งนี้ (Allow from this source)**
3. กดย้อนกลับ 1 ครั้ง แล้วแตะ **ติดตั้ง (Install)** (หากขึ้น Play Protect ให้เลือก **ติดตั้งต่อไป / Install anyway** สำหรับไฟล์ debug build)

---

## วิธีแก้ปัญหา GitHub Actions Build ล้ม (3 สาเหตุหลัก)

1. **เวอร์ชัน Export Template ไม่ตรงกับ Godot Engine**
   - อาการ: Export แจ้งว่า `No export templates found` หรือ `Invalid export template version`
   - วิธีแก้: ตรวจสอบใน `.github/workflows/build-apk.yml` ว่า URL ดาวน์โหลด Godot และ `.tpz` ใช้แท็ก `4.8-stable` ตรงกันทั้งคู่ และแตกไฟล์ลงโฟลเดอร์ชื่อ `~/.local/share/godot/export_templates/4.8.stable/` (ใช้จุด `.` ไม่ใช่ขีด `-`)
2. **Path ของไฟล์ Export Template หรือ Project ผิด**
   - อาการ: `godot --headless --export-debug` หาไฟล์ `templates/` ไม่เจอ หรือสร้าง APK ไม่ได้
   - วิธีแก้: ไฟล์ใน `.tpz` จะถูกแตกมาอยู่ในโฟลเดอร์ `templates/` ก่อน ต้องย้ายไฟล์ภายใน `templates/*` เข้าไปใน `~/.local/share/godot/export_templates/4.8.stable/` โดยตรง (ห้ามซ้อนโฟลเดอร์ `templates` อีกชั้น) และสร้างโฟลเดอร์ `build/` ก่อนสั่ง `--export-debug` รวมถึงรัน `--headless --import` ก่อนทุกครั้ง
3. **หา `debug.keystore` ไม่เจอ หรือรหัสผ่าน/Alias ไม่ตรง**
   - อาการ: ขั้นตอนเซ็น APK ล้มเหลว (`jarsigner` / `apksigner` error หรือ `Keystore file not found`)
   - วิธีแก้: ตรวจสอบว่า `keytool` สร้างไฟล์ `debug.keystore` ไว้ที่ root ของโปรเจกต์ก่อนขั้นตอน export และค่าใน `export_presets.cfg` ตรงกันเป๊ะ:
     - `keystore/debug="debug.keystore"`
     - `keystore/debug_user="androiddebugkey"`
     - `keystore/debug_password="android"`