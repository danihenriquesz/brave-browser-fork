// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

package org.chromium.base;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/** The primary profile always uses the original, unsuffixed Chromium paths. */
public final class BraveProfileCatalog {
    public static final String PRIMARY = "";
    private static final String PREFIX = "name.";
    private static final String SELECTED = "selected";
    private final Map<String, String> mNames = new LinkedHashMap<>();
    private String mSelected = PRIMARY;

    public BraveProfileCatalog(Map<String, ?> values, String personal) {
        mNames.put(PRIMARY, personal);
        for (Map.Entry<String, ?> entry : values.entrySet()) {
            if (!entry.getKey().startsWith(PREFIX) || !(entry.getValue() instanceof String)) {
                continue;
            }
            String id = entry.getKey().substring(PREFIX.length());
            if (id.isEmpty() || validId(id)) {
                mNames.put(id, (String) entry.getValue());
            }
        }
        Object selected = values.get(SELECTED);
        if (selected instanceof String && mNames.containsKey(selected)) {
            mSelected = (String) selected;
        }
    }

    public static boolean validId(String id) {
        if (id.length() != 36) return false;
        try {
            return UUID.fromString(id).toString().equals(id);
        } catch (IllegalArgumentException e) {
            return false;
        }
    }

    public Map<String, String> snapshot() {
        Map<String, String> values = new LinkedHashMap<>();
        values.put(SELECTED, mSelected);
        for (Map.Entry<String, String> entry : mNames.entrySet()) {
            values.put(PREFIX + entry.getKey(), entry.getValue());
        }
        return values;
    }

    public List<String> ids() {
        List<String> ids = new ArrayList<>(mNames.keySet());
        Collections.sort(ids.subList(1, ids.size()), (a, b) -> name(a).compareToIgnoreCase(name(b)));
        return ids;
    }

    public String name(String id) {
        String name = mNames.get(id);
        if (name == null) throw new IllegalArgumentException();
        return name;
    }

    public String selected() {
        return mSelected;
    }

    public void select(String id) {
        if (!mNames.containsKey(id)) throw new IllegalArgumentException();
        mSelected = id;
    }

    public String add(String name) {
        String id = UUID.randomUUID().toString();
        setName(id, name);
        return id;
    }

    public void rename(String id, String name) {
        if (!mNames.containsKey(id)) throw new IllegalArgumentException();
        setName(id, name);
    }

    private void setName(String id, String input) {
        String name = input.trim();
        if (name.isEmpty() || name.codePointCount(0, name.length()) > 40
                || name.codePoints().allMatch(c -> Character.isSpaceChar(c))
                || name.codePoints().anyMatch(c -> Character.isISOControl(c)
                        || (c >= 0x202a && c <= 0x202e) || (c >= 0x2066 && c <= 0x2069))) {
            throw new IllegalArgumentException();
        }
        for (Map.Entry<String, String> entry : mNames.entrySet()) {
            if (!entry.getKey().equals(id) && name.equalsIgnoreCase(entry.getValue())) {
                throw new IllegalArgumentException();
            }
        }
        mNames.put(id, name);
    }

    public void remove(String id, String running) {
        if (!validId(id) || id.equals(running) || id.equals(mSelected) || !mNames.containsKey(id)) {
            throw new IllegalArgumentException();
        }
        mNames.remove(id);
    }
}
