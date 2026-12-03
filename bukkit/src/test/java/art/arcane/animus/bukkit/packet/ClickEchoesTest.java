package art.arcane.animus.bukkit.packet;

import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

/** The item use and swing that follow a click on an NPC in the same client tick belong to the click; later ones are real. */
class ClickEchoesTest {
    @Test void theUseAndSwingInTheClicksTickAreEchoes() {
        ClickEchoes echoes = new ClickEchoes();
        echoes.clicked(1_000);
        assertTrue(echoes.echo(1_000));
        assertTrue(echoes.echo(2_000), "the off-hand use of the same click");
    }

    @Test void theEndOfTheClientsTickClosesTheWindow() {
        ClickEchoes echoes = new ClickEchoes();
        echoes.clicked(1_000);
        echoes.tickEnded();
        assertFalse(echoes.echo(1_500), "a use in a later tick is the player's own");
    }

    @Test void withoutATickEndTheWindowLastsOneTickAtMost() {
        ClickEchoes echoes = new ClickEchoes();
        echoes.clicked(0);
        assertTrue(echoes.echo(ClickEchoes.WINDOW_NANOS));
        assertFalse(echoes.echo(ClickEchoes.WINDOW_NANOS + 1));
        assertFalse(echoes.echo(ClickEchoes.WINDOW_NANOS / 2), "once closed it stays closed until the next click");
    }

    @Test void nothingIsAnEchoWithoutAClick() {
        assertFalse(new ClickEchoes().echo(System.nanoTime()));
    }
}
