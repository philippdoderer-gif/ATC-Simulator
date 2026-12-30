using UnrealBuildTool;

public class ATCSim : ModuleRules
{
	public ATCSim(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		PublicDependencyModuleNames.AddRange(new string[] {
			"Core", "CoreUObject", "Engine", "InputCore", "Slate", "SlateCore", "CesiumRuntime", "ProceduralMeshComponent"
		});
		// the simulation core (Core/) is plain C++ and shared with the command-line tests
		PrivateIncludePaths.Add(System.IO.Path.Combine(ModuleDirectory, "Core"));
		bUseRTTI = false;
		bEnableExceptions = false;
	}
}
