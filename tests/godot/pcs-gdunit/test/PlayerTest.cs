namespace Pcs.Tests;

using System.Threading.Tasks;
using GdUnit4;
using static GdUnit4.Assertions;

[TestSuite]
public class PlayerTest
{
    [TestCase]
    [RequireGodotRuntime]
    public void DefaultSpeed()
    {
        var p = new Player();
        AssertThat(p.Speed).IsEqual(220f);
        p.Free();
    }

    [TestCase]
    [RequireGodotRuntime]
    public async Task LandsOnFloor()
    {
        var runner = ISceneRunner.Load("res://Main.tscn");
        await runner.SimulateFrames(90);
        var player = runner.FindChild("Player") as Player;
        AssertThat(player).IsNotNull();
        AssertThat(player!.Position.Y).IsGreater(470f);
    }
}
