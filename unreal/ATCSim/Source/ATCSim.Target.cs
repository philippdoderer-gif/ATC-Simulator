using UnrealBuildTool;

public class ATCSimTarget : TargetRules
{
	public ATCSimTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Game;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.Add("ATCSim");
	}
}
