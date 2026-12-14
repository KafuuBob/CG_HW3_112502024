public class GameObject {
    Transform transform;
    Mesh mesh;
    String name;
    Shader shader;

    GameObject() {
        transform = new Transform();
    }

    GameObject(String fname) {
        transform = new Transform();
        setMesh(fname);
        String[] sn = fname.split("\\\\");
        name = sn[sn.length - 1].substring(0, sn[sn.length - 1].length() - 4);
        shader = new Shader(new DepthVertexShader(), new DepthFragmentShader());
    }

    void reset() {
        transform.position.setZero();
        transform.rotation.setZero();
        transform.scale.setOnes();
    }

    void setMesh(String fname) {
        mesh = new Mesh(fname);
    }

    void Draw() {
        Matrix4 MVP = main_camera.Matrix().mult(localToWorld());
        for (int i=0; i<mesh.triangles.size(); i++) {
            Triangle triangle = mesh.triangles.get(i);
            Vector3[] position = triangle.verts;
            Vector4[] gl_Position = shader.vertex.main(new Object[]{position}, new Object[]{MVP});
            Vector3[] s_Position = new Vector3[3];
            for (int j = 0; j<gl_Position.length; j++) {
                s_Position[j] = gl_Position[j].homogenized();
            }
            Vector3[] boundbox = findBoundBox(s_Position);
            float minX = map(min( max(boundbox[0].x, -1.0 ), 1.0), -1.0, 1.0, 0.0, renderer_size.z - renderer_size.x);
            float maxX = map(min( max(boundbox[1].x, -1.0 ), 1.0), -1.0, 1.0, 0.0, renderer_size.z - renderer_size.x);
            float minY = map(min( max(boundbox[0].y, -1.0 ), 1.0), -1.0, 1.0, 0.0, renderer_size.w - renderer_size.y);
            float maxY = map(min( max(boundbox[1].y, -1.0 ), 1.0), -1.0, 1.0, 0.0, renderer_size.w - renderer_size.y);
            
            for (int y = int(minY); y < maxY; y++) {
                for (int x = int(minX); x < maxX; x++) {
                    float rx=map(x, 0.0 , renderer_size.z - renderer_size.x, -1, 1);
                    float ry=map(y, 0.0, renderer_size.w - renderer_size.y, -1, 1);
                    if (!pnpoly(rx, ry, s_Position)) continue;
                    int index = y * int(renderer_size.z - renderer_size.x) + x;
                    
                    float z = getDepth(rx, ry, s_Position );
                    Vector4 c = shader.fragment.main(new Object[]{new Vector3(rx, ry, z)});
                    
                    if (GH_DEPTH[index] > z) {
                        GH_DEPTH[index] = z;
                        renderBuffer.pixels[index] = color(c.x * 255, c.y*255, c.z*255);
                    }
                }
            }
        }        
        update();
    }

    void update() {
    }

    void debugDraw() {
        Matrix4 MV  = main_camera.worldView.mult(localToWorld());   // 模型 → 相機座標
        Matrix4 MVP = main_camera.projection.mult(MV);              // 模型 → 裁切座標
        for (int i = 0; i < mesh.triangles.size(); i++) {
            Triangle triangle = mesh.triangles.get(i);

            // ---- Backface culling（在相機座標做，相機在原點）----
            Vector3 a = MV.MulPoint(triangle.verts[0]);
            Vector3 b = MV.MulPoint(triangle.verts[1]);
            Vector3 c = MV.MulPoint(triangle.verts[2]);
            Vector3 normal = Vector3.cross(b.sub(a), c.sub(a));   // OBJ 逆時針 → 指向外側
            // a 是「相機 → 三角形」的向量；法向量跟它同方向 = 背對相機
            if (Vector3.dot(normal, a) >= 0) continue;

            // ---- 3D clipping（在除以 w 之前的裁切座標做）----
            Vector4[] clip_pos = new Vector4[3];
            for (int j = 0; j < 3; j++) {
                clip_pos[j] = MVP.mult(triangle.verts[j].getVector4(1.0));
            }
            drawClippedLine(clip_pos[0], clip_pos[1]);
            drawClippedLine(clip_pos[1], clip_pos[2]);
            drawClippedLine(clip_pos[2], clip_pos[0]);
        }
    }

    // Liang–Barsky：把線段 p0→p1 裁切到 -w<=x<=w、-w<=y<=w、-w<=z<=w 這六個平面內，再畫出來
    void drawClippedLine(Vector4 p0, Vector4 p1) {
        // 每個平面的「有號距離」，>= 0 代表在裁切空間內側
        float[] d0 = { p0.w + p0.x, p0.w - p0.x, p0.w + p0.y, p0.w - p0.y, p0.w + p0.z, p0.w - p0.z };
        float[] d1 = { p1.w + p1.x, p1.w - p1.x, p1.w + p1.y, p1.w - p1.y, p1.w + p1.z, p1.w - p1.z };

        float tIn = 0.0, tOut = 1.0;   // 線段上保留的參數範圍 [tIn, tOut]
        for (int k = 0; k < 6; k++) {
            if (d0[k] < 0 && d1[k] < 0) return;            // 兩端都在這個平面外 → 整條丟掉
            if (d0[k] < 0) {                               // 起點在外：從交點才開始
                tIn = max(tIn, d0[k] / (d0[k] - d1[k]));
            } else if (d1[k] < 0) {                        // 終點在外：到交點就結束
                tOut = min(tOut, d0[k] / (d0[k] - d1[k]));
            }
            if (tIn > tOut) return;                        // 剩下的部分是空的
        }

        Vector4 q0 = lerpClip(p0, p1, tIn);
        Vector4 q1 = lerpClip(p0, p1, tOut);
        if (q0.w <= 1e-6 || q1.w <= 1e-6) return;          // 只剩相機所在的那一點，無法除以 w

        Vector3 s0 = toScreen(q0.homogenized());
        Vector3 s1 = toScreen(q1.homogenized());
        CGLine(s0.x, s0.y, s1.x, s1.y);
    }

    Vector4 lerpClip(Vector4 p0, Vector4 p1, float t) {
        return new Vector4(p0.x + (p1.x - p0.x) * t, p0.y + (p1.y - p0.y) * t,
                           p0.z + (p1.z - p0.z) * t, p0.w + (p1.w - p0.w) * t);
    }

    // NDC (-1~1) → Canvas 上的像素座標
    Vector3 toScreen(Vector3 ndc) {
        return new Vector3(map(ndc.x, -1, 1, renderer_size.x, renderer_size.z),
                           map(ndc.y, -1, 1, renderer_size.y, renderer_size.w), ndc.z);
    }

    String getGameObjectName() {
        return name;
    }

    Matrix4 localToWorld() {
        // TODO HW3
        // You need to calculate the model Matrix here.

        return Matrix4.Trans(transform.position).mult(Matrix4.RotY(transform.rotation.y))
                .mult(Matrix4.RotX(transform.rotation.x)).mult(Matrix4.RotZ(transform.rotation.z))
                .mult(Matrix4.Scale(transform.scale));
    }
    Matrix4 worldToLocal() {
        return Matrix4.Scale(transform.scale.inv()).mult(Matrix4.RotZ(-transform.rotation.z))
                .mult(Matrix4.RotX(-transform.rotation.x)).mult(Matrix4.RotY(-transform.rotation.y))
                .mult(Matrix4.Trans(transform.position.mult(-1)));
    }

    Vector3 forward() {
        return (Matrix4.RotZ(transform.rotation.z).mult(Matrix4.RotX(transform.rotation.y))
                .mult(Matrix4.RotY(transform.rotation.x)).zAxis()).mult(-1);
    }
}
