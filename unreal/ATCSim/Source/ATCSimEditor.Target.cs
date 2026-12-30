using UnrealBuildTool;

public class ATCSimEditorTarget : TargetRules
{
	public ATCSimEditorTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Editor;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.Add("ATCSim");
	}
}
