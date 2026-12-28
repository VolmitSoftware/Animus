package art.arcane.animus.core.gui;

import art.arcane.animus.core.gui.GuiModel.Action;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

/**
 * One holographic menu open for one viewer. The menu is placed in front of the viewer when it opens, as Gloss places
 * it: local x is the viewer's right, y up and z the way they faced. Hover is found every tick by casting the eye ray
 * onto each clickable component's plane; a click arrives through an interaction box and is only accepted when that
 * same ray hits a clickable plane, the nearest one winning. Everything runs on the viewer's owner.
 */
final class MenuSession<P, S> {
    static final double CONTENT_TICKS = 10;
    private final HoloService<P, S> service;
    private final HoloService<P, S>.Viewer viewer;
    final MenuDocument document;
    final Map<String, String> args;
    private final Map<String, String> session = new HashMap<>();
    private final MenuLayout layout;
    private final DisplaySet<P> displays;
    private final GuiActions<P, S> actions;
    private String world;
    private long renderedAt = Long.MIN_VALUE;
    private boolean hidden, closed, relocate;

    MenuSession(HoloService<P, S> service, HoloService<P, S>.Viewer viewer, MenuDocument document, Map<String, String> args, ScreenHost.Pose pose) {
        this.service = service; this.viewer = viewer; this.document = document; this.args = Map.copyOf(args);
        session.putAll(document.vars());
        layout = new MenuLayout(document, (String text) -> service.fill(viewer, text));
        displays = new DisplaySet<>(service.transport());
        actions = new GuiActions<>(new Actions());
        anchor(pose, Math.toRadians(pose.yaw()));
    }

    private void anchor(ScreenHost.Pose pose, double facing) {
        layout.anchor(pose.x(), pose.y(), pose.z(), facing);
        world = HoloService.world(pose);
    }

    boolean closed() { return closed; }
    /** The viewer teleported; the menu moves to where they arrive on the next tick. */
    void relocate() { relocate = true; }
    String world() { return world; }

    /** One owner tick; false once the menu closed itself. */
    boolean tick(ScreenHost.Pose pose, long tick) {
        if (closed) return false;
        if (relocate) { relocate = false; if (!document.followPlayer()) anchor(pose, layout.facing()); }
        if (!pose.in(world)) { close(); return false; }
        double[] origin = layout.origin();
        double[] offset = document.offset();
        double allowed = document.maxDistance() * document.maxDistance() + offset[0] * offset[0] + offset[1] * offset[1] + offset[2] * offset[2];
        if (squared(origin, new double[]{pose.x(), pose.y(), pose.z()}) > allowed) { close(); return false; }
        double feetX = layout.feetX(), feetY = layout.feetY(), feetZ = layout.feetZ();
        if (document.followPlayer() && (Math.abs(pose.x() - feetX) > 1.0E-3 || Math.abs(pose.y() - feetY) > 1.0E-3 || Math.abs(pose.z() - feetZ) > 1.0E-3
                || Math.abs(Math.toRadians(pose.yaw()) - layout.facing()) > 1.0E-3)) anchor(pose, Math.toRadians(pose.yaw()));
        else if (document.lockPosition() && squared(new double[]{pose.x(), pose.y(), pose.z()}, new double[]{feetX, feetY, feetZ}) > 0.01)
            service.host().teleport(viewer.player(), world, feetX, feetY, feetZ, pose.yaw(), pose.pitch());
        GuiExpression.Scope base = scope();
        if (!document.show().test(base)) { if (!hidden) { displays.clear(viewer.player()); hidden = true; } return true; }
        hidden = false;
        if (renderedAt == Long.MIN_VALUE || tick - renderedAt >= CONTENT_TICKS) { layout.read(base); renderedAt = tick; }
        layout.hover(aim(pose));
        displays.apply(viewer.player(), layout.entities());
        return true;
    }

    /** Re-reads list sources, toggle states and text now, for example after a click. */
    void dirty() { renderedAt = Long.MIN_VALUE; }

    void close() {
        if (closed) return;
        closed = true;
        displays.clear(viewer.player());
    }

    /** The client dropped everything already. */
    void forget() { closed = true; displays.forget(); }

    boolean owns(int entityId) { return displays.slot(entityId).isPresent(); }

    /** A click on one of this menu's boxes. It counts only when the eye ray hits a clickable plane. */
    void click(ScreenHost.Pose pose, GuiModel.Click click) {
        if (closed || hidden || !pose.in(world)) return;
        Optional<MenuLayout.Placed> target = aim(pose);
        if (target.isEmpty()) return;
        MenuLayout.Placed piece = target.get();
        if (!piece.component().show().test(scope())) return;
        switch (piece.data()) {
            case MenuDocument.Button button -> actions.click(button.actions(), click, piece.scope());
            case MenuDocument.Toggle toggle -> {
                boolean state = layout.on(piece, toggle);
                if (actions.completes(state ? toggle.falseActions() : toggle.trueActions(), click, piece.scope())) layout.turn(piece, !state);
            }
            case MenuDocument.Tabs tabs -> piece.tab().ifPresent((MenuDocument.Tab tab) -> session.put(tabs.variable(), tab.id()));
            case MenuDocument.Slider slider -> session.put(slider.variable(), MenuLayout.slid(slider, Optional.ofNullable(session.get(slider.variable())), click));
            default -> {}
        }
        dirty();
    }

    private Optional<MenuLayout.Placed> aim(ScreenHost.Pose pose) {
        return layout.aim(new double[]{pose.x(), pose.eyeY(), pose.z()}, HoloService.look(pose.yaw(), pose.pitch()));
    }

    private GuiExpression.Scope scope() {
        return service.scope(viewer, document.id(), session, args, layout.page());
    }

    private static double squared(double[] a, double[] b) {
        double x = a[0] - b[0], y = a[1] - b[1], z = a[2] - b[2];
        return x * x + y * y + z * z;
    }

    private boolean current() { return !closed && viewer.menu() == this; }

    private final class Actions implements GuiActions.Context<P, S> {
        @Override public P player() { return viewer.player(); }
        @Override public UUID id() { return viewer.id(); }
        @Override public ScreenHost<P, S> host() { return service.host(); }
        @Override public Map<String, String> session() { return session; }
        @Override public boolean open() { return current(); }
        @Override public boolean cooldown(String key, int ticks) { return viewer.cooldown(document.id() + "/" + key, ticks); }
        @Override public boolean schedule(int ticks, Runnable work) { return viewer.schedule(ticks, () -> { if (current()) work.run(); }); }
        @Override public void close() { service.closeMenu(viewer); }
        @Override public void refresh() { dirty(); }
        @Override public boolean navigate(GuiModel.Navigate navigate, String target) {
            switch (navigate.mode()) {
                case PAGE -> {
                    layout.page(target);
                    dirty();
                    return true;
                }
                case PUSH -> { service.openMenu(viewer, GuiIds.relative(document.id(), target), Map.of(), true); return false; }
                case REPLACE -> { service.openMenu(viewer, GuiIds.relative(document.id(), target), Map.of(), false); return false; }
                case BACK -> { service.back(viewer); return false; }
                case HOME -> { service.home(viewer); return false; }
                case CLOSE -> { service.closeMenu(viewer); return false; }
            }
            return true;
        }
        @Override public void inventory(String id, Map<String, String> next) { service.closeMenu(viewer); service.openInventory(viewer, GuiIds.relative(document.id(), id), next); }
        @Override public void shop(String id) { service.closeMenu(viewer); service.openShop(viewer, GuiIds.relative(document.id(), id)); }
        @Override public List<Action> named(String name) { return document.actions().getOrDefault(name, List.of()); }
        @Override public Optional<double[]> location() { return Optional.of(layout.origin()); }
    }
}
