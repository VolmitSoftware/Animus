import java.io.*;
import java.lang.reflect.*;
import java.util.*;

/** Prints, for every entity type, the hit box, eye height, first seat, the point it is held by on another body, and shadow radius of the client, grown and as
 *  a baby. A renderer is built with everything it does not need for that left out. */
public class DumpBodies {
    static final String MC = "net.minecraft.";
    /** getAgeScale of a baby where it is not half. */
    static final Map<String, Float> AGE_SCALES = Map.of("minecraft:armadillo", 0.6f, "minecraft:camel", 0.6f, "minecraft:camel_husk", 0.6f, "minecraft:dolphin", 0.65f, "minecraft:goat", 0.55f,
            "minecraft:happy_ghast", 0.2375f, "minecraft:turtle", 0.3f);

    static Field field(Class<?> type, String name) throws Exception {
        for (Class<?> c = type; c != null; c = c.getSuperclass()) {
            try { Field f = c.getDeclaredField(name); f.setAccessible(true); return f; } catch (NoSuchFieldException e) { }
        }
        throw new NoSuchFieldException(name);
    }

    static Object blank(Class<?> type) throws Exception {
        Field unsafe = Class.forName("sun.misc.Unsafe").getDeclaredField("theUnsafe");
        unsafe.setAccessible(true);
        return unsafe.getType().getMethod("allocateInstance", Class.class).invoke(unsafe.get(null), type);
    }

    static String size(Object dimensions) throws Exception {
        Class<?> d = dimensions.getClass();
        Object attachments = d.getMethod("attachments").invoke(dimensions);
        Class<?> kind = Class.forName(MC + "world.entity.EntityAttachment");
        StringBuilder out = new StringBuilder("\"size\":[" + d.getMethod("width").invoke(dimensions) + "," + d.getMethod("height").invoke(dimensions) + "," + d.getMethod("eyeHeight").invoke(dimensions) + "],\"seat\":[");
        Map<?, ?> all = (Map<?, ?>) field(attachments.getClass(), "attachments").get(attachments);
        Object seat = ((List<?>) all.get(kind.getField("PASSENGER").get(null))).get(0), held = ((List<?>) all.get(kind.getField("VEHICLE").get(null))).get(0);
        for (String axis : new String[] {"x", "y", "z"}) out.append(seat.getClass().getField(axis).get(seat)).append(',');
        return out.append(held.getClass().getField("y").get(held)).append(']').toString();
    }

    static Class<?> raw(Type type) {
        return type instanceof ParameterizedType generic ? (Class<?>) generic.getRawType() : (Class<?>) type;
    }

    static Object radius(Object renderer, float ageScale) throws Exception {
        Method create = null, radius = null;
        for (Class<?> c = renderer.getClass(); c != null; c = c.getSuperclass())
            for (Method m : c.getDeclaredMethods()) {
                if (m.getName().equals("createRenderState") && m.getParameterCount() == 0 && create == null) create = m;
                if (m.getName().equals("getShadowRadius") && !m.isBridge() && radius == null) radius = m;
            }
        create.setAccessible(true);
        radius.setAccessible(true);
        Object state = create.invoke(renderer);
        if (ageScale < 1) {
            try {
                field(state.getClass(), "isBaby").set(state, true);
                field(state.getClass(), "ageScale").set(state, ageScale);
            } catch (NoSuchFieldException grownOnly) { }
        }
        return radius.invoke(renderer, state);
    }

    public static void main(String[] args) throws Exception {
        PrintStream out = System.out;
        System.setOut(System.err);
        Class.forName(MC + "SharedConstants").getMethod("tryDetectVersion").invoke(null);
        Class.forName(MC + "server.Bootstrap").getMethod("bootStrap").invoke(null);
        Object types = Class.forName(MC + "core.registries.BuiltInRegistries").getField("ENTITY_TYPE").get(null);
        Class<?> context = Class.forName(MC + "client.renderer.entity.EntityRendererProvider$Context");
        Constructor<?> make = context.getConstructors()[0];
        Object[] parts = new Object[make.getParameterCount()];
        for (int i = 0; i < parts.length; i++) {
            Class<?> type = make.getParameterTypes()[i];
            if (type.getSimpleName().equals("EntityModelSet")) {
                Object roots = Class.forName(MC + "client.model.geom.LayerDefinitions").getMethod("createRoots").invoke(null);
                parts[i] = type.getConstructors()[0].newInstance(roots);
            } else if (!type.isInterface()) parts[i] = blank(type);
        }
        Object given = make.newInstance(parts);
        Class.forName(MC + "client.core.registries.BuiltInClientRegistries").getMethod("bootStrap").invoke(null);
        Object registry = Class.forName(MC + "client.core.registries.BuiltInClientRegistries").getField("ENTITY_RENDERER").get(null);
        Method create = Class.forName(MC + "client.renderer.entity.EntityRendererProvider").getMethod("create", context);
        Class<?> registryType = Class.forName(MC + "core.Registry"), identifier = Class.forName(MC + "resources.Identifier");
        Map<?, ?> avatars = (Map<?, ?>) Class.forName(MC + "client.renderer.entity.EntityRenderers").getMethod("createAvatarRenderers", context).invoke(null, given);
        StringBuilder json = new StringBuilder("{\n");
        boolean first = true;
        for (Field each : Class.forName(MC + "world.entity.EntityTypes").getFields()) {
            if (!each.getType().getSimpleName().equals("EntityType")) continue;
            Object type = each.get(null);
            Object key = registryType.getMethod("getKey", Object.class).invoke(types, type);
            if (!first) json.append(",\n");
            first = false;
            json.append('"').append(key).append("\":{").append(size(type.getClass().getMethod("getDimensions").invoke(type)));
            Object baby = null;
            Class<?> entity = raw(((ParameterizedType) each.getGenericType()).getActualTypeArguments()[0]);
            for (Class<?> c = entity; c != null && baby == null; c = c.getSuperclass()) {
                try { baby = field(c, "BABY_DIMENSIONS").get(null); } catch (NoSuchFieldException none) { }
            }
            float ageScale = AGE_SCALES.getOrDefault(key.toString(), 0.5f);
            if (baby == null && Class.forName(MC + "world.entity.AgeableMob").isAssignableFrom(entity)) {
                Object grown = type.getClass().getMethod("getDimensions").invoke(type);
                baby = grown.getClass().getMethod("scale", float.class).invoke(grown, ageScale);
            }
            Object[] shadow = null;
            Object provider = registryType.getMethod("getValue", identifier).invoke(registry, key);
            boolean avatar = Class.forName(MC + "world.entity.Avatar").isAssignableFrom(entity);
            if (provider != null || avatar) {
                try {
                    Object built = avatar ? avatars.values().iterator().next() : create.invoke(provider, given);
                    shadow = new Object[] {radius(built, 1), field(built.getClass(), "shadowStrength").get(built), radius(built, ageScale)};
                } catch (InvocationTargetException failure) {
                    System.err.println(key + ": no renderer (" + failure.getCause() + ")");
                }
            }
            if (shadow != null) json.append(",\"shadow\":").append(shadow[0]).append(",\"strength\":").append(shadow[1]);
            if (baby != null) {
                json.append(",\"baby\":{").append(size(baby));
                if (shadow != null) json.append(",\"shadow\":").append(shadow[2]);
                json.append('}');
            }
            json.append('}');
        }
        out.print(json.append("\n}\n"));
    }
}
