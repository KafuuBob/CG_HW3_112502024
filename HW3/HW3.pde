import javax.swing.JFileChooser;
import javax.swing.filechooser.FileNameExtensionFilter;

public Vector4 renderer_size;
static public float GH_FOV = 45.0f;
static public float GH_NEAR_MIN = 1e-3f;
static public float GH_NEAR_MAX = 1e-1f;
static public float GH_FAR = 1000.0f;

public boolean debug = true;

public float[] GH_DEPTH;
public PImage renderBuffer;

Engine engine;
Camera main_camera;
Vector3 cam_position;
Vector3 lookat;

void setup() {
    size(1000, 600);
    renderer_size = new Vector4(20, 50, 520, 550);
    cam_position = new Vector3(0, 0, -10);
    lookat = new Vector3(0, 0, 0);
    setDepthBuffer();
    main_camera = new Camera();
    engine = new Engine();

}

void setDepthBuffer(){
    renderBuffer = new PImage(int(renderer_size.z - renderer_size.x) , int(renderer_size.w - renderer_size.y));
    GH_DEPTH = new float[int(renderer_size.z - renderer_size.x) * int(renderer_size.w - renderer_size.y)];
    for(int i = 0 ; i < GH_DEPTH.length;i++){
        GH_DEPTH[i] = 1.0;
        renderBuffer.pixels[i] = color(1.0*250);
    }
}

void draw() {
    background(255);

    engine.run();
    cameraControl();
}

String selectFile() {
    JFileChooser fileChooser = new JFileChooser();
    fileChooser.setCurrentDirectory(new File("."));
    fileChooser.setFileSelectionMode(JFileChooser.FILES_ONLY);
    FileNameExtensionFilter filter = new FileNameExtensionFilter("Obj Files", "obj");
    fileChooser.setFileFilter(filter);

    int result = fileChooser.showOpenDialog(null);
    if (result == JFileChooser.APPROVE_OPTION) {
        String filePath = fileChooser.getSelectedFile().getAbsolutePath();
        return filePath;
    }
    return "";
}


float camYaw = 0, camPitch = 0;
float moveSpeed = 0.1;
float mouseSens = 0.005;
boolean[] keys = new boolean[128];

void keyPressed() {
    if (key < 128) keys[Character.toLowerCase(key)] = true;
}

void keyReleased() {
    if (key < 128) keys[Character.toLowerCase(key)] = false;
}

boolean mouseInCanvas() {
    return mouseX >= renderer_size.x && mouseX <= renderer_size.z
        && mouseY >= renderer_size.y && mouseY <= renderer_size.w;
}

void cameraControl() {
    // 1. 滑鼠拖曳轉頭（只在 Canvas 內）
    if (mousePressed && mouseInCanvas()) {
        camYaw   -= (mouseX - pmouseX) * mouseSens;
        camPitch -= (mouseY - pmouseY) * mouseSens;
        camPitch = constrain(camPitch, radians(-89), radians(89));
    }

    // 2. 前方和右方
    Vector3 forward = new Vector3(sin(camYaw) * cos(camPitch),
                                  sin(camPitch),
                                  cos(camYaw) * cos(camPitch));
    Vector3 up = new Vector3(0, 1, 0);
    Vector3 right = Vector3.cross(forward, up).unit_vector();

    // 3. 鍵盤移動
    if (keys['w']) cam_position = cam_position.add(forward.mult(moveSpeed));
    if (keys['s']) cam_position = cam_position.sub(forward.mult(moveSpeed));
    if (keys['d']) cam_position = cam_position.add(right.mult(moveSpeed));
    if (keys['a']) cam_position = cam_position.sub(right.mult(moveSpeed));
    if (keys['e']) cam_position = cam_position.add(up.mult(moveSpeed));
    if (keys['q']) cam_position = cam_position.sub(up.mult(moveSpeed));
    if (keys['r']) {
        cam_position = new Vector3(0, 0, -10);
        camYaw = 0;
        camPitch = 0;
    }

    // 4. 更新 View 矩陣
    main_camera.setPositionOrientation(cam_position, cam_position.add(forward));
}
