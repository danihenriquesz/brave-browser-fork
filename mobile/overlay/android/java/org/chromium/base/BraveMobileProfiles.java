// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

package org.chromium.base;

import android.content.Context;
import android.content.SharedPreferences;

import org.chromium.build.annotations.NullMarked;
import org.chromium.build.annotations.Nullable;

import java.io.File;
import java.io.IOException;
import java.nio.file.FileVisitResult;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.SimpleFileVisitor;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.Map;

/** Resolve once before Chromium initializes PathUtils or caches application preferences. */
@NullMarked
@SuppressWarnings("UseSharedPreferencesManagerFromChromeCheck")
public final class BraveMobileProfiles {
    private static final String REGISTRY = "brave_mobile_profiles_v1";
    private static String sRunning = BraveProfileCatalog.PRIMARY;
    private static @Nullable File sRoot;
    // SharedPreferences stores listeners weakly. Keep this one for the process lifetime.
    private static SharedPreferences.@Nullable OnSharedPreferenceChangeListener sLockListener;

    private BraveMobileProfiles() {}

    private static SharedPreferences registry(Context context) {
        return context.getSharedPreferences(REGISTRY, Context.MODE_PRIVATE);
    }

    public static BraveProfileCatalog load(Context context, String personal) {
        try (StrictModeContext ignored = StrictModeContext.allowDiskReads()) {
            return new BraveProfileCatalog(registry(context).getAll(), personal);
        }
    }

    public static boolean save(Context context, BraveProfileCatalog catalog) {
        // The restart can kill the current process immediately after this call.
        try (StrictModeContext ignored = StrictModeContext.allowDiskWrites()) {
            SharedPreferences.Editor editor = registry(context).edit().clear();
            for (Map.Entry<String, String> entry : catalog.snapshot().entrySet()) {
                editor.putString(entry.getKey(), entry.getValue());
            }
            return editor.commit();
        }
    }

    public static void initialize(Context base) {
        try (StrictModeContext ignored = StrictModeContext.allowDiskWrites()) {
            sRunning = load(base, "Personal").selected();
            sRoot = null;
            if (sRunning.isEmpty()) return;
            sRoot = root(base, sRunning);
            String defaults = base.getPackageName() + "_preferences";
            SharedPreferences source = base.getSharedPreferences(defaults, Context.MODE_PRIVATE);
            SharedPreferences target =
                    base.getSharedPreferences(preferencesName(base, defaults), Context.MODE_PRIVATE);
            // Keep the app lock and screenshot protection consistent across profile changes.
            String lock = BravePreferenceKeys.BRAVE_BROWSER_LOCK;
            String screenshot = BravePreferenceKeys.BRAVE_BROWSER_LOCK_SCREENSHOT_MODE;
            SharedPreferences.Editor editor = target.edit();
            editor.putBoolean(lock, source.getBoolean(lock, false));
            if (source.contains(screenshot)) {
                editor.putInt(screenshot, source.getInt(screenshot, 0));
            }
            editor.apply();
            sLockListener = (preferences, key) -> {
                if (lock.equals(key) && preferences.contains(lock)) {
                    source.edit().putBoolean(lock, preferences.getBoolean(lock, false)).apply();
                } else if (screenshot.equals(key) && preferences.contains(screenshot)) {
                    source.edit().putInt(screenshot, preferences.getInt(screenshot, 0)).apply();
                }
            };
            target.registerOnSharedPreferenceChangeListener(sLockListener);
        }
    }

    public static String running() {
        return sRunning;
    }

    private static File root(Context base, String id) {
        if (!BraveProfileCatalog.validId(id)) throw new IllegalArgumentException();
        return new File(base.getDir("brave_profiles", Context.MODE_PRIVATE), id);
    }

    public static @Nullable File directory(String name) {
        File root = sRoot;
        if (root == null) return null;
        if (name.contains("/") || name.equals("..") || name.equals(".")) {
            throw new IllegalArgumentException();
        }
        File dir = new File(root, name);
        if (!dir.isDirectory() && !dir.mkdirs() && !dir.isDirectory()) {
            throw new IllegalStateException("Profile directory unavailable");
        }
        return dir;
    }

    public static String preferencesName(Context context, String name) {
        if (sRunning.isEmpty() || !(context.getPackageName() + "_preferences").equals(name)) {
            return name;
        }
        return "brave_profile_" + sRunning;
    }

    /** Caller passes the unwrapped base context. Never follow links outside a profile. */
    public static void erase(Context base, String id) throws IOException {
        if (id.equals(sRunning) || !BraveProfileCatalog.validId(id)
                || load(base, "Personal").ids().contains(id)) {
            throw new IllegalArgumentException();
        }
        Path path = root(base, id).toPath();
        if (Files.exists(path)) {
            Files.walkFileTree(path, new SimpleFileVisitor<Path>() {
                @Override
                public FileVisitResult visitFile(Path file, BasicFileAttributes attrs)
                        throws IOException {
                    Files.delete(file);
                    return FileVisitResult.CONTINUE;
                }

                @Override
                public FileVisitResult postVisitDirectory(Path dir, @Nullable IOException error)
                        throws IOException {
                    if (error != null) throw error;
                    Files.delete(dir);
                    return FileVisitResult.CONTINUE;
                }
            });
        }
        base.deleteSharedPreferences("brave_profile_" + id);
    }
}
