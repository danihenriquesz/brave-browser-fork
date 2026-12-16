// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

package org.chromium.chrome.browser.settings;

import android.app.Activity;
import android.content.Context;
import android.widget.EditText;
import android.widget.Toast;

import androidx.appcompat.app.AlertDialog;
import androidx.preference.Preference;

import org.chromium.base.BraveMobileProfiles;
import org.chromium.base.BraveProfileCatalog;
import org.chromium.base.task.PostTask;
import org.chromium.base.task.TaskTraits;
import org.chromium.build.annotations.NullMarked;
import org.chromium.build.annotations.Nullable;
import org.chromium.chrome.R;
import org.chromium.chrome.browser.BraveRelaunchUtils;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

@NullMarked
final class BraveMobileProfilesDialog {
    private final Activity mActivity;
    private final Preference mRow;

    static void bind(BraveMainPreferencesBase screen, Preference row) {
        BraveMobileProfilesDialog dialog =
                new BraveMobileProfilesDialog(screen.requireActivity(), row);
        dialog.refresh();
        row.setOnPreferenceClickListener(pref -> {
            if (screen.isAdded()) dialog.show();
            return true;
        });
    }

    private BraveMobileProfilesDialog(Activity activity, Preference row) {
        mActivity = activity;
        mRow = row;
    }

    private BraveProfileCatalog catalog() {
        return BraveMobileProfiles.load(mActivity, mActivity.getString(R.string.brave_mobile_personal));
    }

    private void refresh() {
        mRow.setSummary(catalog().name(BraveMobileProfiles.running()));
    }

    private boolean finished() {
        return mActivity.isFinishing() || mActivity.isDestroyed();
    }

    private void failed() {
        if (!finished()) {
            Toast.makeText(mActivity, R.string.brave_mobile_failed, Toast.LENGTH_LONG).show();
        }
    }

    private boolean save(BraveProfileCatalog profiles) {
        if (!BraveMobileProfiles.save(mActivity, profiles)) {
            failed();
            return false;
        }
        refresh();
        return true;
    }

    private void show() {
        if (finished()) return;
        BraveProfileCatalog profiles = catalog();
        List<String> ids = profiles.ids();
        List<String> labels = new ArrayList<>();
        for (String id : ids) {
            String name = profiles.name(id);
            labels.add(id.equals(BraveMobileProfiles.running())
                    ? mActivity.getString(R.string.brave_mobile_active, name) : name);
        }
        new AlertDialog.Builder(mActivity)
                .setTitle(R.string.brave_mobile_profiles)
                .setItems(labels.toArray(new String[0]), (dialog, which) -> options(ids.get(which)))
                .setPositiveButton(R.string.brave_mobile_create, (dialog, which) -> edit(null))
                .setNegativeButton(android.R.string.cancel, null)
                .show();
    }

    private void options(String id) {
        if (finished()) return;
        BraveProfileCatalog profiles = catalog();
        if (!profiles.ids().contains(id)) return;
        AlertDialog.Builder builder = new AlertDialog.Builder(mActivity)
                .setTitle(profiles.name(id))
                .setMessage(R.string.brave_mobile_help)
                .setNeutralButton(R.string.brave_mobile_rename, (dialog, which) -> edit(id));
        if (!id.equals(BraveMobileProfiles.running())) {
            builder.setPositiveButton(R.string.brave_mobile_switch, (dialog, which) -> {
                BraveProfileCatalog current = catalog();
                if (finished() || !current.ids().contains(id)) return;
                current.select(id);
                if (save(current)) BraveRelaunchUtils.restart();
            });
            if (!id.isEmpty() && !id.equals(profiles.selected())) {
                builder.setNegativeButton(R.string.brave_mobile_delete,
                        (dialog, which) -> confirmRemoval(id));
            }
        }
        builder.show();
    }

    private void edit(@Nullable String id) {
        if (finished()) return;
        EditText input = new EditText(mActivity);
        input.setHint(R.string.brave_mobile_name);
        input.setSingleLine(true);
        if (id != null) {
            BraveProfileCatalog profiles = catalog();
            if (!profiles.ids().contains(id)) return;
            input.setText(profiles.name(id));
            input.selectAll();
        }
        AlertDialog dialog = new AlertDialog.Builder(mActivity)
                .setTitle(id == null ? R.string.brave_mobile_create : R.string.brave_mobile_rename)
                .setView(input)
                .setPositiveButton(android.R.string.ok, null)
                .setNegativeButton(android.R.string.cancel, null)
                .show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(view -> {
            if (finished()) return;
            BraveProfileCatalog profiles = catalog();
            String created = null;
            try {
                String name = input.getText().toString();
                if (id == null) created = profiles.add(name);
                else profiles.rename(id, name);
            } catch (IllegalArgumentException ex) {
                input.setError(mActivity.getString(R.string.brave_mobile_invalid));
                return;
            }
            if (!save(profiles)) return;
            dialog.dismiss();
            if (created != null) options(created);
            else show();
        });
    }

    private void confirmRemoval(String id) {
        if (finished()) return;
        BraveProfileCatalog profiles = catalog();
        if (!profiles.ids().contains(id)) return;
        String name = profiles.name(id);
        new AlertDialog.Builder(mActivity)
                .setTitle(R.string.brave_mobile_delete)
                .setMessage(mActivity.getString(R.string.brave_mobile_confirm, name))
                .setNegativeButton(android.R.string.cancel, null)
                .setPositiveButton(R.string.brave_mobile_delete, (dialog, which) -> {
                    if (finished()) return;
                    BraveProfileCatalog current = catalog();
                    if (!current.ids().contains(id) || !name.equals(current.name(id))) return;
                    try {
                        current.remove(id, BraveMobileProfiles.running());
                    } catch (IllegalArgumentException ex) {
                        failed();
                        return;
                    }
                    if (!save(current)) return;
                    Context base = mActivity.getApplication().getBaseContext();
                    PostTask.postTask(TaskTraits.USER_VISIBLE_MAY_BLOCK, () -> {
                        try {
                            BraveMobileProfiles.erase(base, id);
                        } catch (IOException | RuntimeException ex) {
                            PostTask.postTask(TaskTraits.UI_DEFAULT, this::failed);
                        }
                    });
                    show();
                }).show();
    }
}
