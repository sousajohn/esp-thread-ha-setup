package androidx.collection;

import java.util.AbstractSet;
import java.util.HashSet;
import java.util.Iterator;

public class ArraySet<E> extends AbstractSet<E> {
    private final HashSet<E> delegate = new HashSet<>();

    public ArraySet() {}
    public ArraySet(int capacity) {}

    @Override public Iterator<E> iterator() { return delegate.iterator(); }
    @Override public int size() { return delegate.size(); }
    @Override public boolean add(E e) { return delegate.add(e); }
    @Override public boolean remove(Object o) { return delegate.remove(o); }
    @Override public boolean contains(Object o) { return delegate.contains(o); }
    @Override public void clear() { delegate.clear(); }

    public int indexOf(Object key) {
        int i = 0;
        for (E e : delegate) { if (e != null && e.equals(key)) return i; i++; }
        return -1;
    }
    public E valueAt(int index) {
        int i = 0;
        for (E e : delegate) { if (i++ == index) return e; }
        return null;
    }
    public E removeAt(int index) {
        E v = valueAt(index);
        if (v != null) delegate.remove(v);
        return v;
    }
}
