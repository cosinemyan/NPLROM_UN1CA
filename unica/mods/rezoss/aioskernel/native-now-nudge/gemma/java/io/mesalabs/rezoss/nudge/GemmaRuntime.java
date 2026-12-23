package io.mesalabs.rezoss.nudge;

import android.content.Context;
import android.net.Uri;
import android.os.SystemClock;
import android.provider.Settings;
import android.util.Log;
import com.google.ai.edge.litertlm.*;
import org.json.*;
import java.io.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.util.concurrent.*;

/** Serialized local LiteRT engine. Model data stays in AIOS private storage. */
final class GemmaRuntime {
    static final class Model {
        final String label,file,hash;final long size;
        Model(String label,String file,long size,String hash){this.label=label;this.file=file;this.size=size;this.hash=hash;}
    }
    // Pinned LiteRT-LM 0.19.0-compatible GPU files; one is kept at a time.
    static final Model[] MODELS={
        new Model("Gemma 4 E2B","gemma-4-E2B-it.litertlm",2588147712L,"181938105e0eefd105961417e8da75903eacda102c4fce9ce90f50b97139a63c"),
        new Model("Qwen3 0.6B","Qwen3-0.6B_dynamic_wi4b32_afp32.litertlm",343490560L,"bf1aba9ce8d963124407353c6aa4cbf72eba78db21ae133de983eac672ce83e0"),
    };
    static final String IDLE_SETTING="rezoss_gemma_idle_seconds";
    private static GemmaRuntime instance;
    static synchronized GemmaRuntime get(Context context){
        if(instance==null)instance=new GemmaRuntime(context.getApplicationContext());
        return instance;
    }
    private final Context context;
    private final File dir,marker,cache;
    private final ThreadPoolExecutor nativeWorker=new ThreadPoolExecutor(1,1,0,TimeUnit.SECONDS,new ArrayBlockingQueue<Runnable>(2));
    private final ScheduledExecutorService idle=Executors.newSingleThreadScheduledExecutor(r->{Thread t=new Thread(r,"gemma-idle");t.setDaemon(true);return t;});
    private volatile long lastUse=SystemClock.elapsedRealtime();
    private volatile boolean loaded;
    private int engineContext;
    private long engine; // Native objects are created/deleted only on nativeWorker.
    private LiteRtLmJni jni;
    private GemmaRuntime(Context c){
        // Directory name predates multi-model support; existing Gemma imports stay valid.
        context=c;dir=new File(c.getFilesDir(),"gemma4-e2b");marker=new File(dir,"verified.json");
        cache=new File(c.getCacheDir(),"gemma4-"+GemmaBuild.BACKEND);
        idle.scheduleAtFixedRate(()->{
            long limit=idleMs();
            if(loaded&&SystemClock.elapsedRealtime()-lastUse>limit&&nativeWorker.getActiveCount()==0){
                try{nativeWorker.execute(()->{if(SystemClock.elapsedRealtime()-lastUse>limit)unload();});}catch(RejectedExecutionException ignored){}
            }
        },5,5,TimeUnit.SECONDS);
    }
    long idleMs(){
        int seconds;
        try{seconds=Settings.Global.getInt(context.getContentResolver(),IDLE_SETTING,30);}catch(Exception e){seconds=30;}
        return Math.max(10,Math.min(600,seconds))*1000L;
    }
    private Model verified(){
        try{
            if(Files.isSymbolicLink(marker.toPath())||marker.length()>1024)return null;
            JSONObject m=new JSONObject(new String(Files.readAllBytes(marker.toPath()),"UTF-8"));
            for(Model x:MODELS){
                File f=new File(dir,x.file);
                if(x.hash.equals(m.getString("sha256"))&&!Files.isSymbolicLink(f.toPath())&&f.length()==x.size
                        &&m.getLong("size")==x.size&&m.getLong("modified")==f.lastModified())return x;
            }
        }catch(Exception e){}
        return null;
    }
    boolean filesPresent(){return verified()!=null;}
    String status(){
        Model m=verified();
        return (m==null?"Local model":m.label)+" · "+GemmaBuild.BACKEND.toUpperCase()+"\n"
            +(m==null?"Import a supported model to enable local inference"
                :(loaded?"Model verified · engine ready":"Model verified · engine not loaded")+"\nUnloads after "+idleMs()/1000+" s idle");
    }
    private void load()throws Exception{load(1024);}
    private void load(int contextTokens)throws Exception{
        if(engine!=0&&engineContext==contextTokens)return;
        if(engine!=0)unload();
        Model m=verified();
        if(m==null)throw new IOException("gemma_model_missing");
        if(!cache.isDirectory()&&!cache.mkdirs())throw new IOException("gemma_cache_unavailable");
        jni=LiteRtLmJni.INSTANCE;jni.nativeSetMinLogSeverity(2);
        long started=SystemClock.elapsedRealtime();
        engine=jni.nativeCreateEngine(new File(dir,m.file).toString(),GemmaBuild.BACKEND,"","",contextTokens,0,cache.toString(),true,Boolean.FALSE,"","","",4,0,0,-1,null,null);
        if(engine==0)throw new IOException("gemma_load_failed");
        engineContext=contextTokens;loaded=true;Log.i("RezossGemma","engine_ready model="+m.file+" backend="+GemmaBuild.BACKEND+" contextTokens="+engineContext+" loadMs="+(SystemClock.elapsedRealtime()-started));
    }
    private void unload(){if(engine!=0){jni.nativeDeleteEngine(engine);engine=0;loaded=false;Log.i("RezossGemma","engine_unloaded");}}
    private abstract class Job<T> implements Callable<T> {
        final TextBackend.Control control;final Object gate=new Object();
        volatile boolean aborted;long conversation;
        Job(TextBackend.Control c){control=c;}
        void check()throws IOException{
            if(aborted||control.cancelled()||SystemClock.elapsedRealtime()>=control.deadline())throw new IOException("deadline_or_cancelled");
        }
        void cancel(){synchronized(gate){aborted=true;if(conversation!=0)jni.nativeConversationCancelProcess(conversation);}}
        public final T call()throws Exception{
            try{check();lastUse=SystemClock.elapsedRealtime();return execute();}
            finally{
                synchronized(gate){if(conversation!=0){jni.nativeDeleteConversation(conversation);conversation=0;}}
                lastUse=SystemClock.elapsedRealtime();
            }
        }
        abstract T execute()throws Exception;
        void open(int limit)throws Exception{open(limit,1024);}
        void open(int limit,int contextTokens)throws Exception{
            load(contextTokens);check();
            synchronized(gate){
                check();conversation=jni.nativeCreateConversation(engine,new SamplerConfig(1,1.0,0.0,0),"[]","[]",null,"{}",false,null,null,null,null,false,limit,new ThinkingConfig(false,0),false,Boolean.FALSE,null);
            }
        }
        String send(String prompt,int limit)throws Exception{return send(prompt,limit,false);}
        String send(String prompt,int limit,boolean allowPartial)throws Exception{
            return send(prompt,limit,allowPartial,prompt.startsWith("You help diagnose Samsung UN1CA")?4096:1024);
        }
        String send(String prompt,int limit,boolean allowPartial,int contextTokens)throws Exception{
            open(limit,contextTokens);check();
            String message=new JSONObject().put("role","user").put("content",new JSONArray().put(new JSONObject().put("type","text").put("text",prompt))).toString();
            String raw=jni.nativeSendMessage(conversation,message,"{}",null,null,null,null,limit,new ThinkingConfig(false,0),0,null);
            check();
            boolean limited=limit>1&&jni.nativeConversationGetBenchmarkInfo(conversation).getLastDecodeTokenCount()>=limit;
            if(limited&&!allowPartial)throw new IOException("gemma_output_limit");
            JSONArray parts=new JSONObject(raw).getJSONArray("content");StringBuilder text=new StringBuilder();
            for(int i=0;i<parts.length();i++){
                JSONObject part=parts.getJSONObject(i);
                if(!"text".equals(part.optString("type")))throw new IOException("gemma_nontext_output");
                text.append(part.getString("text"));
            }
            if(text.length()==0&&limit>1)throw new IOException("gemma_empty_output");
            return text.toString()+(limited?"\n\n[Incomplete: local AI reached its output limit. Ask a narrower follow-up; this is not a complete diagnosis.]":"");
        }
    }
    private <T>T await(Job<T> job)throws Exception{
        Future<T> future;
        try{future=nativeWorker.submit(job);}catch(RejectedExecutionException e){throw new IOException("gemma_busy");}
        try{
            while(true){
                job.check();long remaining=job.control.deadline()-SystemClock.elapsedRealtime();
                try{T value=future.get(Math.max(1,Math.min(50,remaining)),TimeUnit.MILLISECONDS);job.check();return value;}
                catch(TimeoutException wait){}
            }
        }catch(InterruptedException e){job.cancel();future.cancel(false);Thread.currentThread().interrupt();throw new IOException("cancelled",e);}
        catch(ExecutionException e){Throwable cause=e.getCause();if(cause instanceof Exception)throw (Exception)cause;throw new IOException("gemma_native_failed",cause);}
        catch(Exception e){job.cancel();future.cancel(false);throw e;}
    }
    static TextBackend.Control budget(long deadline){return new TextBackend.Control(){public boolean cancelled(){return Thread.currentThread().isInterrupted();}public long deadline(){return deadline;}public void process(java.lang.Process p){}};}
    void prepare(long deadline)throws Exception{await(new Job<Boolean>(budget(deadline)){Boolean execute()throws Exception{load();check();return true;}});}
    String generate(String prompt,int tokens,TextBackend.Control control)throws Exception{
        if(prompt==null||prompt.isEmpty()||prompt.length()>20000)throw new IOException("gemma_prompt_size");
        long started=SystemClock.elapsedRealtime();
        String out=await(new Job<String>(control){String execute()throws Exception{return send(GemmaPrompts.adapt(prompt),tokens,prompt.startsWith("You help diagnose Samsung UN1CA")||prompt.startsWith("Analyze this untrusted Android log excerpt."));}});
        Log.i("RezossGemma","generation backend="+GemmaBuild.BACKEND+" elapsedMs="+(SystemClock.elapsedRealtime()-started)+" chars="+out.length());
        return out;
    }
    String generateMemory(String prompt,TextBackend.Control control)throws Exception {
        if(prompt==null||prompt.isEmpty()||prompt.length()>MemoryContract.MAX_INPUT_CHARS)throw new IOException("memory_input_size");
        return await(new Job<String>(control){String execute()throws Exception {
            send(prompt,1,false,MemoryContract.CONTEXT_TOKENS);
            int count=jni.nativeConversationGetBenchmarkInfo(conversation).getLastPrefillTokenCount();
            if(!MemoryContract.fits(count))throw new IOException("memory_context_limit");
            // Free the counting conversation before constructing generation;
            // both use the same 20000-token GPU engine and chat format.
            synchronized(gate){jni.nativeDeleteConversation(conversation);conversation=0;}
            check();return send(prompt,MemoryContract.OUTPUT_TOKENS,false,MemoryContract.CONTEXT_TOKENS);
        }});
    }
    int count(String prompt,TextBackend.Control control)throws Exception{
        TextBackend.Control actual=control==null?budget(SystemClock.elapsedRealtime()+15000):control;
        // SDK exposes no tokenizer-only JNI call. Native prefill plus one discarded
        // token provides a conservative count including Gemma's chat delimiters.
        return await(new Job<Integer>(actual){Integer execute()throws Exception{
            send(prompt,1,prompt.startsWith("You help diagnose Samsung UN1CA")||prompt.startsWith("Analyze this untrusted Android log excerpt."));return jni.nativeConversationGetBenchmarkInfo(conversation).getLastPrefillTokenCount();
        }});
    }
    void importModel(Uri uri,TextBackend.Control control)throws Exception{
        await(new Job<Boolean>(control){Boolean execute()throws Exception{
            unload();if(!dir.isDirectory()&&!dir.mkdirs())throw new IOException("gemma_directory_unavailable");
            long max=0;for(Model x:MODELS)max=Math.max(max,x.size);
            File part=new File(dir,"model-import.part");MessageDigest digest=MessageDigest.getInstance("SHA-256");long copied=0;
            try{
                try(InputStream in=context.getContentResolver().openInputStream(uri);FileOutputStream out=new FileOutputStream(part)){
                    if(in==null)throw new IOException("gemma_input_unavailable");
                    byte[] buf=new byte[1024*1024];int n;
                    while((n=in.read(buf))!=-1){check();copied+=n;if(copied>max)throw new IOException("gemma_model_size");digest.update(buf,0,n);out.write(buf,0,n);}
                    out.getFD().sync();
                }
                StringBuilder hash=new StringBuilder();for(byte b:digest.digest())hash.append(String.format(java.util.Locale.ROOT,"%02x",b&255));
                Model chosen=null;boolean sized=false;
                for(Model x:MODELS){if(copied==x.size){sized=true;if(x.hash.equals(hash.toString()))chosen=x;}}
                if(chosen==null)throw new IOException(sized?"gemma_model_hash":"gemma_model_size");
                check();Files.deleteIfExists(marker.toPath());
                File model=new File(dir,chosen.file);
                Files.move(part.toPath(),model.toPath(),StandardCopyOption.REPLACE_EXISTING,StandardCopyOption.ATOMIC_MOVE);
                JSONObject data=new JSONObject().put("sha256",chosen.hash).put("size",chosen.size).put("modified",model.lastModified());
                File pending=new File(dir,"verified.part");Files.write(pending.toPath(),data.toString().getBytes("UTF-8"));
                Files.move(pending.toPath(),marker.toPath(),StandardCopyOption.REPLACE_EXISTING,StandardCopyOption.ATOMIC_MOVE);
                for(Model x:MODELS)if(x!=chosen)Files.deleteIfExists(new File(dir,x.file).toPath());
                load();check();return true;
            }finally{Files.deleteIfExists(part.toPath());}
        }});
    }
    /** Releases the engine now; false while a request is running. */
    boolean unloadNow(){
        if(nativeWorker.getActiveCount()>0)return false;
        try{nativeWorker.submit(this::unload).get(10,TimeUnit.SECONDS);return !loaded;}
        catch(Exception e){return false;}
    }
    /** Deletes the imported model so nothing can load until a new import. */
    void removeModel(TextBackend.Control control)throws Exception{
        await(new Job<Boolean>(control){Boolean execute()throws Exception{
            unload();Files.deleteIfExists(marker.toPath());
            for(Model x:MODELS)Files.deleteIfExists(new File(dir,x.file).toPath());
            Files.deleteIfExists(new File(dir,"model-import.part").toPath());
            Files.deleteIfExists(new File(dir,"verified.part").toPath());
            Log.i("RezossGemma","model_removed");return true;
        }});
    }
}
