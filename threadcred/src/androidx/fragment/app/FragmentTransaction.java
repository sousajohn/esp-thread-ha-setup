package androidx.fragment.app;
public class FragmentTransaction {
    public FragmentTransaction add(Fragment f, String tag) { return this; }
    public FragmentTransaction add(int id, Fragment f, String tag) { return this; }
    public FragmentTransaction remove(Fragment f) { return this; }
    public FragmentTransaction commitAllowingStateLoss() { return this; }
    public int commit() { return 0; }
    public int commitNow() { return 0; }
}
