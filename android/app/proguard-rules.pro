# Giữ các class được tạo bằng reflection, R8 xoá nhầm làm app crash khi mở bản release

# ML Kit Pose Detection: registrar khởi tạo qua ComponentDiscovery
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_** { *; }
-dontwarn com.google.mlkit.**

# Room/WorkManager (dùng bởi plugin): lớp *_Impl được sinh ra và gọi bằng reflection
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.** { *; }

# flutter_local_notifications: dùng Gson để lưu lịch nhắc
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
