import org.chromium.base.BraveProfileCatalog;

import java.util.Map;

public final class ProfileTests {
    private static void rejects(Runnable action) {
        try {
            action.run();
            throw new AssertionError("Invalid operation accepted");
        } catch (IllegalArgumentException expected) {}
    }

    public static void main(String[] args) {
        BraveProfileCatalog profiles = new BraveProfileCatalog(Map.of(), "Pessoal");
        assert profiles.selected().isEmpty();
        String id = profiles.add(" Trabalho ");
        String other = profiles.add("../path 🧑‍💻");
        assert BraveProfileCatalog.validId(id) && !id.equals(other);
        assert !other.contains("/");
        assert profiles.name(id).equals("Trabalho");
        rejects(() -> profiles.add("trabalho"));
        rejects(() -> profiles.add(" "));
        rejects(() -> profiles.add("a\nb"));
        rejects(() -> profiles.add("x".repeat(41)));
        rejects(() -> profiles.select(other + "/.."));
        profiles.rename(id, "Gabinete");
        profiles.select(id);
        BraveProfileCatalog next = new BraveProfileCatalog(profiles.snapshot(), "Personal");
        assert next.selected().equals(id) && next.name(id).equals("Gabinete");
        assert next.name("").equals("Pessoal");
        rejects(() -> next.remove("", id));
        rejects(() -> next.remove(id, ""));
        next.select("");
        rejects(() -> next.remove(id, id));
        next.remove(id, "");
        assert next.ids().size() == 2 && !next.ids().contains(id);
        BraveProfileCatalog broken = new BraveProfileCatalog(
                Map.of("name.../bad", "Bad", "selected", "../bad"), "Pessoal");
        assert broken.selected().isEmpty() && broken.ids().size() == 1;
        System.out.println("Android profile catalogue tests passed");
    }
}
