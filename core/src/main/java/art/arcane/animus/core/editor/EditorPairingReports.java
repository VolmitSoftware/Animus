package art.arcane.animus.core.editor;

import art.arcane.animus.core.config.EditorNotifySettings;
import art.arcane.volmlib.util.editor.EditorRefusal;
import art.arcane.volmlib.util.editor.EditorTokens;
import art.arcane.volmlib.util.editor.service.EditorReports;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.function.Consumer;

/** What becomes of pairing links and tokens, for the audit and the in-game notices. */
final class EditorPairingReports implements EditorReports<EditorScope> {
    /** The address and path of an audited event no request caused. */
    static final String SERVER = "server";
    private static final String PAIR = "POST /v1/pair", FORGET = "DELETE /v1/token";

    private final EditorNotices notices;
    private final Consumer<EditorAudit.Entry> audit;

    EditorPairingReports(EditorNotices notices, Consumer<EditorAudit.Entry> audit) {
        this.notices = Objects.requireNonNull(notices);
        this.audit = Objects.requireNonNull(audit);
    }

    @Override public void paired(EditorTokens.Token<EditorScope> token, String address) {
        audit.accept(new EditorAudit.Entry("pair", Optional.of(token.id()), token.admin(), address, PAIR, List.of(), "paired"));
        notice(EditorNotifySettings.Kind.PAIR, EditorNotices.Who.of(token), "paired", "");
    }

    @Override public void unpaired(String tokenId, EditorRefusal.Code code, String address) {
        audit.accept(new EditorAudit.Entry("pair", Optional.of(tokenId), Optional.empty(), address, PAIR, List.of(), code.wireName()));
    }

    @Override public void refused(EditorTokens.Open<EditorScope> link, String why) {
        notice(EditorNotifySettings.Kind.REFUSED, new EditorNotices.Who(link.tokenId(), link.grant().label(), link.grant().admin()), "could not pair:", why);
    }

    @Override public void revoked(EditorTokens.Token<EditorScope> token, String cause, Optional<String> address) {
        audit.accept(new EditorAudit.Entry("revoke", Optional.of(token.id()), token.admin(), address.orElse(SERVER), address.isPresent() ? FORGET : SERVER, List.of(), "revoked " + cause));
        notice(EditorNotifySettings.Kind.REVOKE, EditorNotices.Who.of(token), "was revoked", cause);
    }

    @Override public void commandsDropped(EditorTokens.Token<EditorScope> token, String cause) {
        audit.accept(new EditorAudit.Entry("scope-dropped", Optional.of(token.id()), token.admin(), SERVER, SERVER, List.of(), EditorScope.APPLY_COMMANDS.wireName() + " dropped " + cause));
    }

    private void notice(EditorNotifySettings.Kind kind, EditorNotices.Who who, String verb, String detail) {
        notices.record(new EditorNotices.Event(kind, who, verb, detail, List.of(), Optional.empty(), List.of()));
    }
}
