package androidx.collection;
import java.util.HashMap;
public class SimpleArrayMap<K, V> {
    private HashMap<K,V> m = new HashMap<>();
    public V get(Object k) { return m.get(k); }
    public V put(K k, V v) { return m.put(k, v); }
    public V remove(Object k) { return m.remove(k); }
    public int size() { return m.size(); }
    public boolean isEmpty() { return m.isEmpty(); }
    public void clear() { m.clear(); }
    public boolean containsKey(Object k) { return m.containsKey(k); }
    public K keyAt(int i) { return (K)m.keySet().toArray()[i]; }
    public V valueAt(int i) { return (V)m.values().toArray()[i]; }
    public int indexOfKey(Object k) {
        int i=0;
        for(K key : m.keySet()) { if(key.equals(k)) return i; i++; }
        return -1;
    }
}
