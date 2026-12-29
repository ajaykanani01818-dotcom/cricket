# R8 keep rules for release builds.
#
# WorkManager (used by the Google Mobile Ads SDK) creates its Room database
# through generated classes that are looked up BY NAME. Without these rules
# R8 renames them and the app crashes on launch with
# "Failed to create an instance of androidx.work.impl.WorkDatabase".
-keep class androidx.work.** { *; }
-keep class androidx.work.impl.** { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class **_Impl { *; }
-keepclassmembers class * extends androidx.room.RoomDatabase { *; }
-dontwarn androidx.work.**
