package art.arcane.animus.api;

import java.util.*;

/**
 * Expected rejection and unavailable capability are distinct from execution failure.
 *
 * @param <T> value type
 * @param status result status
 * @param value result value when present
 * @param diagnostics diagnostics explaining the result
 */
public record Outcome<T>(Status status,Optional<T> value,List<Diagnostic> diagnostics) {
    /**
     * How a call ended; every status but OK carries diagnostics. {@code INVALID}: bad input. {@code NOT_FOUND}: no such NPC,
     * player, entity or behavior. {@code CONFLICT}: an id or revision clash. {@code UNAVAILABLE}: not possible now, or not on
     * this platform. {@code BUSY}: Animus's queues are full. {@code CANCELLED}: stopped before it finished. {@code FAILED}:
     * a fault. {@code TIMED_OUT}: a module action or condition ran past its deadline.
     */
    public enum Status { OK, INVALID, NOT_FOUND, CONFLICT, UNAVAILABLE, BUSY, CANCELLED, FAILED, TIMED_OUT }
    public Outcome {Objects.requireNonNull(status);value=Objects.requireNonNull(value);diagnostics=List.copyOf(diagnostics);if(status!=Status.OK && value.isPresent())throw new IllegalArgumentException("Rejected outcome cannot carry a value");}
    /**
     * A successful result.
     *
     * @param value the result, not null
     * @param <T> value type
     * @return OK with the value
     */
    public static <T> Outcome<T> ok(T value){return new Outcome<>(Status.OK,Optional.of(value),List.of());}
    /**
     * A result without a value and one ERROR diagnostic on the field {@code $}.
     *
     * @param status any status but OK
     * @param code machine-readable reason, such as {@code npc-missing}
     * @param message what went wrong, for people
     * @param <T> value type
     * @return the refusal
     */
    public static <T> Outcome<T> rejected(Status status,String code,String message){
        if(status==Status.OK)throw new IllegalArgumentException("Use ok");
        return new Outcome<>(status,Optional.empty(),List.of(new Diagnostic(Diagnostic.Severity.ERROR,code,"$",message)));
    }
}
