using Godot;

public partial class Main : Node2D
{
    [Export]
    public int Jumps { get; set; }

    public override void _Ready()
    {
        GetNode<Player>("Player").Jumped += () => Jumps++;
    }
}
