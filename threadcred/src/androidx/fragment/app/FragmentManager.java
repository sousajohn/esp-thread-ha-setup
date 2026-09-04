package androidx.fragment.app;
import java.util.HashMap;
public class FragmentManager {
    private HashMap<String, Fragment> fragments = new HashMap<>();
    public void beginTransaction() {}
    public Fragment findFragmentByTag(String tag) { return fragments.get(tag); }
    public FragmentTransaction beginTransaction2() { return new FragmentTransaction(); }
}
