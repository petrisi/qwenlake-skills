using Godot;

public partial class Player : CharacterBody2D
{
    [Signal]
    public delegate void JumpedEventHandler();

    [Export]
    public float Speed { get; set; } = 220f;

    [Export]
    public float JumpVelocity { get; set; } = -420f;

    private readonly float _gravity = ProjectSettings.GetSetting("physics/2d/default_gravity").AsSingle();

    public override void _PhysicsProcess(double delta)
    {
        Vector2 v = Velocity;
        if (!IsOnFloor())
            v.Y += _gravity * (float)delta;
        if (Input.IsActionJustPressed("jump") && IsOnFloor())
        {
            v.Y = JumpVelocity;
            EmitSignal(SignalName.Jumped);
        }
        v.X = Input.GetAxis("move_left", "move_right") * Speed;
        Velocity = v;
        MoveAndSlide();
    }
}
