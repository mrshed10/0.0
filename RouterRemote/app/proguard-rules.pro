# The root daemon is started by name through app_process and talks to hidden framework
# classes by reflection: keep it intact.
-keep class com.routerremote.daemon.** { *; }
-keep class com.routerremote.shared.** { *; }
-keep class org.lsposed.hiddenapibypass.** { *; }
-dontwarn org.lsposed.hiddenapibypass.**
