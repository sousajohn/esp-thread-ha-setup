package io.homeassistant.threadcred;

import android.app.Activity;
import android.os.Bundle;
import android.util.Log;
import com.google.android.gms.threadnetwork.ThreadBorderAgent;
import com.google.android.gms.threadnetwork.ThreadNetwork;
import com.google.android.gms.threadnetwork.ThreadNetworkCredentials;

public class MainActivity extends Activity {
    static final String TAG = "ThreadCred";
    static final String TLV = "0e080000000000010000000300000e4a0300001a35060004001fffe0020846bff3ed050d59130708fdc2e06ab81e337605104d55ba984e681bdf2f7299840f805ce7030b4553502d42522d34354630010270a40410fee0a60156acbef5577f455d545298480c0402a0f7f8";
    static final String BORDER_AGENT_ID = "bd952cfcfd75d197e74448497aa7efd5";

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        byte[] tlvBytes = hexToBytes(TLV);
        byte[] agentId = hexToBytes(BORDER_AGENT_ID);
        ThreadBorderAgent agent = ThreadBorderAgent.newBuilder(agentId).build();
        ThreadNetworkCredentials creds = ThreadNetworkCredentials.fromActiveOperationalDataset(tlvBytes);
        ThreadNetwork.getClient(this)
            .addCredentials(agent, creds)
            .addOnSuccessListener(unused -> {
                Log.i(TAG, "SUCCESS: Thread credentials added!");
                finish();
            })
            .addOnFailureListener(e -> {
                Log.e(TAG, "FAILED: " + e.getMessage());
                finish();
            });
        Log.i(TAG, "addCredentials called, waiting for system dialog...");
    }

    static byte[] hexToBytes(String hex) {
        int len = hex.length();
        byte[] out = new byte[len / 2];
        for (int i = 0; i < len; i += 2)
            out[i / 2] = (byte) Integer.parseInt(hex.substring(i, i + 2), 16);
        return out;
    }
}
