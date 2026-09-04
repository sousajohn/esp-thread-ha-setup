package androidx.core.content;
import android.content.Context;
public class ContextCompat {
    public static <T> T getSystemService(Context ctx, Class<T> cls) {
        return ctx.getSystemService(cls);
    }
}
