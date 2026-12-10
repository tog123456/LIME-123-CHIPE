`default_nettype none

module tt_um_gamepad_pmod_demo (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path
    input  wire       ena,      // always 1 when powered
    input  wire       clk,      // 25.175 MHz clock
    input  wire       rst_n     // reset_n - low to reset
);

  // Built-in 640x480 @ 60Hz VGA Timing Counters
  reg [9:0] h_cnt = 0;
  reg [9:0] v_cnt = 0;

  always @(posedge clk) begin
    if (!rst_n) begin
      h_cnt <= 0;
      v_cnt <= 0;
    end else begin
      if (h_cnt == 799) begin
        h_cnt <= 0;
        if (v_cnt == 524)
          v_cnt <= 0;
        else
          v_cnt <= v_cnt + 1;
      end else begin
        h_cnt <= h_cnt + 1;
      end
    end
  end

  wire hsync = ~(h_cnt >= 656 && h_cnt < 752);
  wire vsync = ~(v_cnt >= 490 && v_cnt < 492);
  wire video_active = (h_cnt < 640) && (v_cnt < 480);
  wire [9:0] pix_x = h_cnt;
  wire [9:0] pix_y = v_cnt;

  // Official Gamepad Pmod Module (Connects your Galaxy Book 4 Arrow Keys!)
  wire gp_up, gp_down, gp_left, gp_right, gp_a, gp_b, gp_x, gp_y, gp_l, gp_r, gp_start, gp_select, gp_present;

  gamepad_pmod_single gamepad (
    .rst_n(rst_n),
    .clk(clk),
    .pmod_data(ui_in[6]),
    .pmod_clk(ui_in[5]),
    .pmod_latch(ui_in[4]),
    .b(gp_b), .y(gp_y), .select(gp_select), .start(gp_start),
    .up(gp_up), .down(gp_down), .left(gp_left), .right(gp_right),
    .a(gp_a), .x(gp_x), .l(gp_l), .r(gp_r),
    .is_present(gp_present)
  );

  // Move using Arrow Keys OR number keys 0 & 1
  wire move_up   = gp_up   || (ui_in[0] && !ui_in[1]);
  wire move_down = gp_down || (ui_in[1] && !ui_in[0]);

  // Game positions
  reg [9:0] ball_x = 320;
  reg [9:0] ball_y = 240;
  reg ball_dx = 1;
  reg ball_dy = 1;
  reg [9:0] p1_y = 200;
  reg [9:0] ai_y = 200;

  // Update game once per frame (60 FPS)
  wire frame_tick = (h_cnt == 0 && v_cnt == 480);

  always @(posedge clk) begin
    if (!rst_n) begin
      ball_x <= 320;
      ball_y <= 240;
      ball_dx <= 1;
      ball_dy <= 1;
      p1_y <= 200;
      ai_y <= 200;
    end else if (frame_tick) begin
      // Player Paddle Control
      if (move_up && !move_down) begin
        if (p1_y > 20) p1_y <= p1_y - 5;
        else p1_y <= 16;
      end else if (move_down && !move_up) begin
        if (p1_y < 380) p1_y <= p1_y + 5;
        else p1_y <= 384;
      end

      // AI Paddle Control
      if (ai_y + 40 < ball_y && ai_y < 384)
        ai_y <= ai_y + 3;
      else if (ai_y + 40 > ball_y && ai_y > 16)
        ai_y <= ai_y - 3;

      // Ball Horizontal Movement & Paddle Bounce
      if (ball_dx) begin
        if (ball_x >= 592 && ball_x <= 608 && ball_y + 12 >= ai_y && ball_y <= ai_y + 80)
          ball_dx <= 0;
        else if (ball_x >= 624) begin
          ball_x <= 320;
          ball_dx <= 0;
        end else
          ball_x <= ball_x + 4;
      end else begin
        if (ball_x <= 40 && ball_x >= 24 && ball_y + 12 >= p1_y && ball_y <= p1_y + 80)
          ball_dx <= 1;
        else if (ball_x <= 8) begin
          ball_x <= 320;
          ball_dx <= 1;
        end else
          ball_x <= ball_x - 4;
      end

      // Ball Vertical Movement & Wall Bounce
      if (ball_dy) begin
        if (ball_y >= 460) ball_dy <= 0;
        else ball_y <= ball_y + 3;
      end else begin
        if (ball_y <= 12) ball_dy <= 1;
        else ball_y <= ball_y - 3;
      end
    end
  end

  // Draw Paddles, Ball, and Center Net
  wire is_p1   = (pix_x >= 24 && pix_x < 36)  && (pix_y >= p1_y && pix_y < p1_y + 80);
  wire is_ai   = (pix_x >= 604 && pix_x < 616) && (pix_y >= ai_y && pix_y < ai_y + 80);
  wire is_ball = (pix_x >= ball_x && pix_x < ball_x + 12) && (pix_y >= ball_y && pix_y < ball_y + 12);
  wire is_net  = (pix_x >= 318 && pix_x < 322) && (pix_y[4] == 1'b1);

  wire [1:0] R = !video_active ? 2'b00 : (is_ball || is_p1) ? 2'b11 : 2'b00;
  wire [1:0] G = !video_active ? 2'b00 : (is_ball || is_p1 || is_ai || is_net) ? 2'b11 : 2'b01;
  wire [1:0] B = !video_active ? 2'b00 : (is_ball || is_ai) ? 2'b11 : 2'b00;

  // Tiny VGA Pmod Pinout
  assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
  assign uio_out = 0;
  assign uio_oe  = 0;
  wire _unused_ok = &{ena, uio_in[7:0], ui_in[7], ui_in[3:2], gp_left, gp_right, gp_a, gp_b, gp_x, gp_y, gp_l, gp_r, gp_start, gp_select, gp_present};

endmodule

