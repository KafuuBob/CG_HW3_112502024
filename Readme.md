# CG Lab 2 — 2D Rasterization Engine

> 學號：`112502024`　姓名：`張凱翔`

## 完成項目

- [✅] Rotation Matrix (Y-axis)
- [✅] Matrix4::makeRotX(float a)
- [✅] Model Transformation (Model Matrix)
- [✅] Camera Transformation (View Matrix)
- [✅] Perspective Rendering (Projection Matrix)
- [✅] Depth Buffer
- [✅] Camera Control
- [✅] Backculling
- [✅] Bonus: 3D Clipping

---

## 操作說明

| 操作 | 效果 |
|---|---|
| W / S | 相機前進 / 後退 |
| A / D | 相機左移 / 右移 |
| Q / E | 相機下降 / 上升 |
| 在 Canvas 內拖曳滑鼠 | 轉動視角（yaw / pitch） |
| R | 重置相機 |
| 左上第一個按鈕 | 載入 `.obj` 模型（範例在 `data/Meshes/`） |
| 左上第二個按鈕 | 切換 Debug 模式（顯示三角形邊線） |

> 操作鍵盤前，請先點一下 Canvas，讓視窗取得鍵盤焦點。

---

## 1. 旋轉矩陣（Rotation X / Y / Z）

### 截圖

![rotation](images/rotation.png)

### 做法

從 `MulPoint` 的寫法可以看出 `Matrix4` 是**列優先、矩陣乘在向量左邊**。三個函式都先呼叫 `makeIdentity()`，再把 cos、sin 填進對應的四格。

```java
void makeRotX(float a) {
    makeIdentity();
    m[5] = cos(a);  m[6]  = -sin(a);
    m[9] = sin(a);  m[10] =  cos(a);
}
void makeRotY(float a) {
    makeIdentity();
    m[0] =  cos(a);  m[2]  = sin(a);
    m[8] = -sin(a);  m[10] = cos(a);
}
```

### 驗證

- `RotX(π/2)·(0,1,0) = (0,0,1)`、`RotY(π/2)·(0,0,1) = (1,0,0)`、`RotZ(π/2)·(1,0,0) = (0,1,0)`
- `Rot(θ)·Rot(−θ)` 三個軸都等於單位矩陣

### 思考題：Yaw、Pitch、Roll

這個框架以 **Y 軸為上方向**，所以：

| 旋轉軸 | 動作 | 名稱 |
|---|---|---|
| Y 軸 | 左右轉頭 | **Yaw** |
| X 軸 | 抬頭、低頭 | **Pitch** |
| Z 軸 | 歪頭 | **Roll** |

HW2 是以 Z 軸為上的慣例（Z = Yaw），這次要對調。

---

## 2. 模型矩陣（localToWorld）

### 截圖

![model matrix](images/model.gif)

### 做法

```java
Matrix4 localToWorld() {
    return Matrix4.Trans(transform.position)
            .mult(Matrix4.RotY(transform.rotation.y))
            .mult(Matrix4.RotX(transform.rotation.x))
            .mult(Matrix4.RotZ(transform.rotation.z))
            .mult(Matrix4.Scale(transform.scale));
}
```

### 發現

- 矩陣從右往左作用：**先縮放、再旋轉、最後平移**，模型才會繞自己的中心自轉。
- 旋轉順序取 **Y·X·Z**，是因為框架提供的 `worldToLocal()` 是 `S⁻¹·Rz⁻¹·Rx⁻¹·Ry⁻¹·T⁻¹`。利用 `(ABC)⁻¹ = C⁻¹B⁻¹A⁻¹` 反推，`localToWorld` 必須是 `T·Ry·Rx·Rz·S`，兩者才會互為反矩陣。
- 驗證：`localToWorld() × worldToLocal()` 等於單位矩陣；模型原點會被搬到 `transform.position`。

---

## 3. 相機矩陣（View / LookAt）

### 做法

先算出相機自己的三個軸，再組成「反向旋轉 × 反向平移」：

```java
Vector3 up = new Vector3(0, 1, 0);
Vector3 f = Vector3.sub(lookat, pos).unit_vector();   // 往前
Vector3 r = Vector3.cross(f, up).unit_vector();       // 往右
Vector3 u = Vector3.cross(r, f);                      // 真正的往上

Matrix4 R = new Matrix4(r, u, f.mult(-1));            // 三個軸放在列上
R.m[15] = 1;
worldView = R.mult(Matrix4.Trans(pos.mult(-1)));
```

### 發現

- 依照 OpenGL 慣例，相機看向 **−Z**，所以第三列放 `−f`，相機前方的物體在相機座標中 z 為負。
- `u` 要用 `r × f` 重算，因為 `(0,1,0)` 只是「大概朝上」，相機往下看時並不垂直於 `f`。
- **陷阱**：`new Matrix4(a, b, c)` 會把 `m[15]` 設成 0，一定要補 `m[15] = 1`，否則所有點的 w 都會是 0。
- 驗證：相機位置被轉到原點；lookat 點落在視線正中央（x = y = 0、z < 0）。
- 限制：相機正上方或正下方看時，`f` 和 `up` 平行，外積為零向量，會產生 NaN。在相機控制中限制 pitch 來避免。

---

## 4. 投影矩陣（Perspective Projection）

### 截圖

![perspective](images/perspective.gif)

### 做法

```java
float t = 1.0f / tan(radians(GH_FOV) / 2.0f);
float aspect = (float) w / h;
projection = Matrix4.Zero();
projection.m[0]  = t / aspect;
projection.m[5]  = -t;                           // 翻轉 y，原因見下方
projection.m[10] = -(f + n) / (f - n);
projection.m[11] = -2.0f * f * n / (f - n);
projection.m[14] = -1.0f;                        // 讓 w = -z，產生透視
```

### 發現

- **為什麼 `m[5]` 是 `−t`**：用標準公式時，模型是**上下顛倒**的。追查 `GameObject.Draw()` 發現，畫面第 0 列（最上方）對應的是 NDC 的 y = −1，而且 `image()` 輸出時沒有翻轉，也就是說框架的螢幕座標 y 朝下。所以在投影時把 y 乘上 −1，模型就轉正了。
- 框架的 `inverseProjection()` 只讀 `m[0]`、`m[5]`、`m[10]`、`m[11]`、`m[14]`，正好對應這個矩陣的非零格。
- 三個陷阱：`tan()` 吃弧度要用 `radians()`；`w / h` 是整數除法要轉 `float`；要從 `Zero()` 開始，讓 `m[15] = 0`。
- 驗證：近平面上的點 z = −1、遠平面上的點 z = +1；同樣大小的物體距離加倍時，畫面上大小減半。

---

## 5. 深度緩衝（getDepth）

### 截圖

![depth](images/depth.png)

### 做法：重心座標內插

三角形內一點 P 的權重，等於「P 對面那塊小三角形」佔整個三角形的面積比，深度用同樣的權重混合三個頂點的 z：

```java
float area = (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y);
if (abs(area) < 1e-12) return 1.0;   // 退化三角形，當作最遠
float w0 = ((b.x - x) * (c.y - y) - (c.x - x) * (b.y - y)) / area;
float w1 = ((c.x - x) * (a.y - y) - (a.x - x) * (c.y - y)) / area;
float w2 = 1.0 - w0 - w1;
return w0 * a.z + w1 * b.z + w2 * c.z;
```

### 發現

- 面積使用**有號面積**，不取絕對值。三角形不論順時針或逆時針，分子分母會同時變號，結果相同。這點很重要，因為投影時翻轉了 y，所有三角形在畫面上的方向都反過來了。
- **直接在螢幕上線性內插 z 是精確的**：投影後 `z_ndc = A + B/w`，而 `1/w` 在螢幕上是線性的，所以 `z_ndc` 也是。拿一個深度 5 到 30 的傾斜三角形，在上面隨機取 1000 個點比對，最大誤差只有約 3×10⁻¹⁶（浮點誤差）。UV、顏色等屬性就沒有這個性質，需要透視校正。

### 思考題：為什麼結果看起來不明顯？

透視投影後的深度與距離是**非線性**關係（正比於 1/距離），而且 near = 0.1、far = 1000 的比例非常懸殊：

| 與相機的距離 | NDC 深度 |
|---|---|
| 1 | 0.800 |
| 5 | 0.960 |
| 10 | 0.980 |
| 100 | 0.998 |

距離 1 到 100 的深度全部擠在 0.80 ~ 0.998 之間，乘以 255 後都是接近白色的淺灰，和背景（250）幾乎分不出來。把相機拉近或調大 near，深淺差異就會比較明顯：

| 預設（相機在 z = −10） | 相機拉近 |
|---|---|
| ![depth far](images/depth_far.png) | ![depth near](images/depth_near.png) |

---

## 6. 相機控制（cameraControl）

### 截圖

![camera control](images/camera.gif)

### 做法：第一人稱自由飛行

用 yaw、pitch 兩個角度描述視線方向，換算成前方向量；每一幀再呼叫 `setPositionOrientation(pos, pos + forward)`。

```java
if (mousePressed && mouseInCanvas()) {
    camYaw   -= (mouseX - pmouseX) * mouseSens;
    camPitch -= (mouseY - pmouseY) * mouseSens;
    camPitch = constrain(camPitch, radians(-89), radians(89));
}
Vector3 forward = new Vector3(sin(camYaw) * cos(camPitch),
                              sin(camPitch),
                              cos(camYaw) * cos(camPitch));
Vector3 right = Vector3.cross(forward, up).unit_vector();
if (keys['w']) cam_position = cam_position.add(forward.mult(moveSpeed));
// ... A/S/D/Q/E 同理
main_camera.setPositionOrientation(cam_position, cam_position.add(forward));
```

### 發現

- **pitch 限制在 ±89°**：pitch 到 90° 時 forward 和 up 平行，View 矩陣會產生 NaN，模型消失。
- **yaw 用 `-=`**：在這個座標系統中 yaw 增加是往左轉，所以滑鼠往右拖要減少 yaw。
- `right` 的算法和 View 矩陣的 `r = f × up` 相同，所以按 D 時相機一定往畫面右邊移動。
- 用 `keyPressed()` / `keyReleased()` 記錄每個鍵的狀態，才能同時按兩個鍵（例如 W + D 斜走）；Processing 內建的 `key` 只記得最後一個鍵。
- 只有滑鼠在 Canvas 範圍內才轉動視角，避免拖曳 Inspector 滑桿時相機跟著轉。

---

## 7. 背面剔除（Backface Culling）

### 截圖

| 剔除前 | 剔除後 |
|---|---|
| ![before culling](images/cull_before.png) | ![after culling](images/cull_after.png) |

### 做法

把三角形轉到**相機座標**（相機在原點），用外積算法向量。OBJ 頂點為逆時針，法向量朝外；若法向量和「相機 → 三角形」的向量同方向，代表背對相機，跳過不畫。

```java
Matrix4 MV = main_camera.worldView.mult(localToWorld());
Vector3 a = MV.MulPoint(triangle.verts[0]);
Vector3 b = MV.MulPoint(triangle.verts[1]);
Vector3 c = MV.MulPoint(triangle.verts[2]);
Vector3 normal = Vector3.cross(b.sub(a), c.sub(a));
if (Vector3.dot(normal, a) >= 0) continue;   // 背面
```

### 發現

- 選擇在相機座標判斷，而不是在螢幕上看頂點順時針或逆時針，有兩個原因：
  1. 投影時翻轉了 y，螢幕上的順逆時針判斷會跟著反過來；
  2. 頂點在相機後方（w < 0）時，除以 w 會讓螢幕上的方向判斷錯誤。
- 驗證（cube.obj）：正面看保留 2/12 個三角形（1 個面）；轉 45° 保留 4 個（2 個面）；再傾斜保留 6 個（3 個面）。bunny 約保留 47%。
- 只在 `debugDraw` 做剔除。填色的 `Draw()` 已經有深度緩衝處理遮擋，而且 `quad.obj`、`ground.obj` 這類單面模型，如果填色也剔除，從背面看會整個消失。

---

## Bonus：3D 裁切（3D Clipping）

### 截圖

| 裁切前 | 裁切後 |
|---|---|
| ![before clipping](images/clip_before.png) | ![after clipping](images/clip_after.png) |

### 做法：Liang–Barsky（在齊次裁切座標）

在**除以 w 之前**，用 6 個平面 `−w ≤ x, y, z ≤ w` 裁切每條邊。對每個平面計算兩端點的有號距離（例如 `w + x`、`w − x`），≥ 0 代表在內側：

- 兩端都在外側 → 整條線丟掉
- 只有起點在外側 → `tIn = max(tIn, t)`
- 只有終點在外側 → `tOut = min(tOut, t)`
- 交點參數 `t = d0 / (d0 − d1)`；若 `tIn > tOut`，線段已完全被切掉

```java
float[] d0 = { p0.w + p0.x, p0.w - p0.x, p0.w + p0.y, p0.w - p0.y, p0.w + p0.z, p0.w - p0.z };
float[] d1 = { p1.w + p1.x, p1.w - p1.x, p1.w + p1.y, p1.w - p1.y, p1.w + p1.z, p1.w - p1.z };
float tIn = 0.0, tOut = 1.0;
for (int k = 0; k < 6; k++) {
    if (d0[k] < 0 && d1[k] < 0) return;
    if (d0[k] < 0)      tIn  = max(tIn,  d0[k] / (d0[k] - d1[k]));
    else if (d1[k] < 0) tOut = min(tOut, d0[k] / (d0[k] - d1[k]));
    if (tIn > tOut) return;
}
// 取 tIn、tOut 兩點 → 除以 w → 映射到螢幕 → CGLine
```

### 發現

- **一定要在除以 w 之前裁切**：頂點在相機後方時 w < 0，先除以 w 會讓點翻到畫面另一側，畫出橫跨整個畫面的錯誤線條。在裁切座標先用近平面（`w + z ≥ 0`）切掉，就不會有這個問題。
- 驗證：從內部延伸到 x = 3 的線在 x = 1 被切斷；兩端都在外側的線不畫；穿過整個畫面的線只留 −1 ~ 1；一端在相機後方的線停在近平面。

---

## LLM 使用說明

本次作業使用 Claude作為學習輔助，主要以一步一步引導的方式進行。
由claude提出思路及簡約程式碼框架，由我撰寫完成後測試，如果遇到問題再向AI求助解決方法，並在實作過程中釐清觀念。