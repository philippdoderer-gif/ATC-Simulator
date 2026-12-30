#include "SATCHud.h"
#include "ATCSettings.h"
#include "ATCUtil.h"
#include "ATCWorld.h"
#include "SATCRadar.h"
#include "Framework/Application/SlateApplication.h"
#include "Styling/CoreStyle.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Input/SCheckBox.h"
#include "Widgets/Input/SComboBox.h"
#include "Widgets/Input/SEditableTextBox.h"
#include "Widgets/Input/SSlider.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SScrollBox.h"
#include "Widgets/Layout/SWrapBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#define LOCTEXT_NAMESPACE "ATCHud"

static FSlateFontInfo HudFont(int32 Size, const char* Style = "Regular") { return FCoreStyle::GetDefaultFontStyle(Style, Size); }

TSharedRef<SWidget> SATCHud::Panel(TSharedRef<SWidget> Content)
{
	return SNew(SBorder)
		.BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
		.BorderBackgroundColor(FLinearColor(0.02f, 0.03f, 0.05f, 0.78f))
		.Padding(10)
		[
			Content
		];
}

TSharedRef<SWidget> SATCHud::Button(const FText& Text, TFunction<void()> OnClick)
{
	return SNew(SButton)
		.ContentPadding(FMargin(8, 4))
		.OnClicked_Lambda([OnClick]() { OnClick(); return FReply::Handled(); })
		[
			SNew(STextBlock).Text(Text).Font(HudFont(10))
		];
}

void SATCHud::Construct(const FArguments& InArgs)
{
	World = InArgs._World;
	for (const TCHAR* T : {TEXT("Clear"), TEXT("Few clouds"), TEXT("Overcast"), TEXT("Rain"), TEXT("Fog")}) WeatherOpts.Add(MakeShared<FString>(T));
	TWeakObjectPtr<AATCWorld> W = World;

	ChildSlot
	[
		SNew(SOverlay)
		.Visibility(EVisibility::SelfHitTestInvisible)
		// radar scope (centre)
		+ SOverlay::Slot().Padding(FMargin(290, 10, 330, 250))
		[
			SAssignNew(Radar, SATCRadar).World(World.Get())
		]
		// status panel (top left)
		+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Top).Padding(10)
		[
			SNew(SBox).WidthOverride(260)
			[
				Panel(SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight()
				[
					SNew(STextBlock).Font(HudFont(13, "Bold")).Text_Lambda([W]()
					{
						if (!W.IsValid() || !W->Sim.ap) return FText::GetEmpty();
						return FText::FromString(FString::Printf(TEXT("%s - %s"), *AtcToF(W->Sim.ap->icao), *AtcToF(W->Sim.ap->name)));
					})
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0, 2)
				[
					SNew(STextBlock).Font(HudFont(11)).Text_Lambda([W]()
					{
						return W.IsValid() ? FText::FromString(FString::Printf(TEXT("Score %d"), W->Sim.score)) : FText::GetEmpty();
					})
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0, 2)
				[
					SNew(STextBlock).Font(HudFont(11)).Text_Lambda([W]()
					{
						if (!W.IsValid()) return FText::GetEmpty();
						const float H = W->GetHour();
						return FText::FromString(FString::Printf(TEXT("Local time %02d:%02d"), (int32)H, (int32)(FMath::Fmod(H, 1.f) * 60.f)));
					})
				]
				+ SVerticalBox::Slot().AutoHeight()
				[
					SNew(SHorizontalBox)
					+ SHorizontalBox::Slot().FillWidth(1).VAlign(VAlign_Center)
					[
						SNew(SSlider).MinValue(0.f).MaxValue(24.f)
						.Value_Lambda([W]() { return W.IsValid() ? W->GetHour() : 12.f; })
						.OnValueChanged_Lambda([W](float V) { if (W.IsValid()) W->SetHour(V); })
					]
					+ SHorizontalBox::Slot().AutoWidth().Padding(6, 0, 0, 0)
					[
						SNew(SCheckBox)
						.IsChecked_Lambda([W]() { return W.IsValid() && W->GetLiveTime() ? ECheckBoxState::Checked : ECheckBoxState::Unchecked; })
						.OnCheckStateChanged_Lambda([W](ECheckBoxState S) { if (W.IsValid()) W->SetLiveTime(S == ECheckBoxState::Checked); })
						[
							SNew(STextBlock).Text(LOCTEXT("Live", "Live")).Font(HudFont(10))
						]
					]
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0, 4)
				[
					SNew(SComboBox<TSharedPtr<FString>>)
					.OptionsSource(&WeatherOpts)
					.InitiallySelectedItem(WeatherOpts[1])
					.OnGenerateWidget_Lambda([](TSharedPtr<FString> S) -> TSharedRef<SWidget> { return SNew(STextBlock).Text(FText::FromString(*S)).Font(HudFont(10)); })
					.OnSelectionChanged_Lambda([this, W](TSharedPtr<FString> S, ESelectInfo::Type)
					{
						if (W.IsValid() && S.IsValid()) W->SetWeather(WeatherOpts.IndexOfByKey(S));
					})
					[
						SNew(STextBlock).Font(HudFont(10)).Text_Lambda([this, W]()
						{
							const int32 I = W.IsValid() ? W->GetWeather() : 1;
							return FText::FromString(WeatherOpts.IsValidIndex(I) ? *WeatherOpts[I] : FString());
						})
					]
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0, 2)
				[
					SNew(SCheckBox)
					.IsChecked_Lambda([W]() { return W.IsValid() && W->bTrack ? ECheckBoxState::Checked : ECheckBoxState::Unchecked; })
					.OnCheckStateChanged_Lambda([W](ECheckBoxState S) { if (W.IsValid()) W->bTrack = S == ECheckBoxState::Checked; })
					[
						SNew(STextBlock).Text(LOCTEXT("Bino", "Binoculars on selected")).Font(HudFont(10))
					]
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0, 2)
				[
					SNew(SCheckBox)
					.IsChecked_Lambda([W]() { return W.IsValid() && W->bRadar ? ECheckBoxState::Checked : ECheckBoxState::Unchecked; })
					.OnCheckStateChanged_Lambda([W](ECheckBoxState S) { if (W.IsValid()) W->bRadar = S == ECheckBoxState::Checked; })
					[
						SNew(STextBlock).Text(LOCTEXT("Radar", "Radar scope")).Font(HudFont(10))
					]
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0, 4)
				[
					Button(LOCTEXT("Menu", "Main menu"), [W]() { if (W.IsValid()) W->BackToMenu(); })
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0, 4)
				[
					SNew(STextBlock).AutoWrapText(true).Font(HudFont(9)).ColorAndOpacity(FLinearColor(1.f, 0.8f, 0.4f))
					.Text_Lambda([W]() { return W.IsValid() ? FText::FromString(W->StatusLine()) : FText::GetEmpty(); })
				]
				+ SVerticalBox::Slot().AutoHeight()
				[
					SNew(STextBlock).Font(HudFont(8)).ColorAndOpacity(FLinearColor(0.6f, 0.62f, 0.66f))
					.Text(LOCTEXT("Keys", "Drag: look   Wheel: zoom   Click aircraft: select"))
				])
			]
		]
		// flight strips (top right)
		+ SOverlay::Slot().HAlign(HAlign_Right).VAlign(VAlign_Top).Padding(10)
		[
			SNew(SBox).WidthOverride(310).MaxDesiredHeight(560)
			[
				Panel(SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight().Padding(0, 0, 0, 6)
				[
					SNew(STextBlock).Text(LOCTEXT("Strips", "Flight strips")).Font(HudFont(12, "Bold"))
				]
				+ SVerticalBox::Slot().FillHeight(1)
				[
					SNew(SScrollBox)
					+ SScrollBox::Slot()
					[
						SAssignNew(Strips, SVerticalBox)
					]
				])
			]
		]
		// radio log, buttons and input (bottom)
		+ SOverlay::Slot().VAlign(VAlign_Bottom).Padding(10)
		[
			SNew(SBox).HeightOverride(230)
			[
				Panel(SNew(SVerticalBox)
				+ SVerticalBox::Slot().FillHeight(1)
				[
					SAssignNew(LogBox, SScrollBox)
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0, 6)
				[
					SAssignNew(Buttons, SWrapBox).UseAllottedSize(true).InnerSlotPadding(FVector2D(6, 4))
				]
				+ SVerticalBox::Slot().AutoHeight()
				[
					SAssignNew(Input, SEditableTextBox)
					.Font(HudFont(11))
					.HintText(LOCTEXT("Hint", "or type: Lufthansa 456 cleared to land runway 26 right   (Enter to transmit)"))
					.ClearKeyboardFocusOnCommit(false)
					.OnTextCommitted_Lambda([this, W](const FText& T, ETextCommit::Type How)
					{
						if (How != ETextCommit::OnEnter || !W.IsValid()) return;
						W->Transmit(T.ToString());
						if (Input.IsValid()) Input->SetText(FText::GetEmpty());
					})
				])
			]
		]
	];
	RebuildButtons();
}

void SATCHud::RebuildButtons()
{
	if (!Buttons.IsValid()) return;
	Buttons->ClearChildren();
	TWeakObjectPtr<AATCWorld> W = World;
	if (!W.IsValid()) return;
	const atc::Sim& S = W->Sim;
	auto Add = [&](const FText& T, const TCHAR* Cmd)
	{
		const FString C = Cmd;
		Buttons->AddSlot()[Button(T, [W, C]() { if (W.IsValid()) W->QuickCommand(C); })];
	};
	// buttons depend on the selected flight: radar, tower or ground
	const FString Sel = W->Selected();
	const atc::RFlight* R = W->Sim.FindRadar(AtcToS(Sel));
	const atc::Flight* F = W->Sim.FindFlight(AtcToS(Sel));
	if (R || (!F && S.Local("C") && !S.Local("T") && !S.Local("G")))
	{
		Add(LOCTEXT("RC", "Radar contact"), TEXT("contact"));
		Add(LOCTEXT("DCT", "Direct IF"), TEXT("dctif"));
		Add(LOCTEXT("Down", "Descend 2000 ft"), TEXT("down"));
		Add(LOCTEXT("Up", "Climb 2000 ft"), TEXT("up"));
		Add(LOCTEXT("ILS", "Cleared ILS"), TEXT("ils"));
		Add(LOCTEXT("TWR", "Contact tower"), TEXT("tower"));
		Add(LOCTEXT("Next", "Next sector"), TEXT("next"));
		return;
	}
	const bool bGround = F ? F->ctl == "G" : (S.Local("G") && !S.Local("T"));
	if (bGround)
	{
		Add(LOCTEXT("Push", "Pushback"), TEXT("push"));
		Add(LOCTEXT("Taxi", "Taxi to runway"), TEXT("taxi"));
		Add(LOCTEXT("Stand", "Taxi to stand"), TEXT("stand"));
		Add(LOCTEXT("Hold", "Hold position"), TEXT("hold"));
		Add(LOCTEXT("Cont", "Continue"), TEXT("cont"));
	}
	else
	{
		Add(LOCTEXT("Land", "Cleared to land"), TEXT("land"));
		Add(LOCTEXT("Lineup", "Line up"), TEXT("lineup"));
		Add(LOCTEXT("Takeoff", "Takeoff"), TEXT("takeoff"));
		Add(LOCTEXT("Go", "Go around"), TEXT("go"));
	}
}

static FString StateName(const std::string& St)
{
	static const TMap<FString, FString> Names = {
		{TEXT("ready_push"), TEXT("req. pushback")}, {TEXT("ready_taxi"), TEXT("req. taxi")}, {TEXT("vacated"), TEXT("req. taxi to stand")},
		{TEXT("final"), TEXT("final")}, {TEXT("rollout"), TEXT("landing roll")}, {TEXT("vacate"), TEXT("vacating")}, {TEXT("taxi_in"), TEXT("taxi in")},
		{TEXT("pushback"), TEXT("pushback")}, {TEXT("taxi_out"), TEXT("taxi out")}, {TEXT("hold"), TEXT("holding short")}, {TEXT("lineup"), TEXT("lining up")},
		{TEXT("lined"), TEXT("lined up")}, {TEXT("takeoff"), TEXT("takeoff")}, {TEXT("goaround"), TEXT("go-around")}};
	const FString K = AtcToF(St);
	const FString* V = Names.Find(K);
	return V ? *V : K;
}

// text and colour of one strip, read live every frame (the rows themselves are only rebuilt when flights come or go)
static bool StripInfo(const AATCWorld* W, const FString& Cs, FString& OutText, FLinearColor& OutColor)
{
	if (!W) return false;
	const atc::Sim& S = W->Sim;
	const std::string Key = AtcToS(Cs);
	bool bDep = false, bYours = false;
	bool bFound = false;
	for (auto& F : S.C)
	{
		if (F->cs != Key) continue;
		const FString Lat = F->ils ? FString::Printf(TEXT("ILS %s"), *AtcToF(F->rw))
			: (!F->dct.empty() ? TEXT("dct ") + AtcToF(F->dct) : (F->th >= 0 ? FString::Printf(TEXT("hdg %03d"), (int32)F->th) : FString()));
		const FString Alt = F->alt >= 6000 ? FString::Printf(TEXT("FL%03d"), (int32)(F->alt / 100.0)) : FString::Printf(TEXT("%d ft"), (int32)F->alt);
		const TCHAR* Trend = F->ta > F->alt + 50 ? TEXT("+") : (F->ta < F->alt - 50 ? TEXT("-") : TEXT("="));
		bYours = S.Local("C");
		bDep = F->dep;
		OutText = FString::Printf(TEXT("%s %s  %s %s %s\n%s %s %d kt  %s%s%s"), F->dep ? TEXT("DEP") : TEXT("ARR"), *AtcToF(F->cs), *AtcToF(F->typ),
			F->dep ? TEXT("to") : TEXT("from"), *AtcToF(F->other), *Alt, Trend, (int32)F->spd, *Lat, F->conflict ? TEXT("  CONFLICT") : TEXT(""), bYours ? TEXT("") : TEXT("  (RDR)"));
		bFound = true;
		break;
	}
	if (!bFound)
		for (auto& F : S.P)
		{
			if (F->cs != Key) continue;
			bYours = S.Local(F->ctl);
			bDep = F->dep;
			OutText = FString::Printf(TEXT("%s %s  %s %s %s\nRWY %s  %s%s%s"), F->dep ? TEXT("DEP") : TEXT("ARR"), *AtcToF(F->cs), *AtcToF(F->typ),
				F->dep ? TEXT("to") : TEXT("from"), *AtcToF(F->other), *AtcToF(F->rw), *StateName(F->st), F->clr ? TEXT("  CLR") : TEXT(""),
				bYours ? TEXT("") : (F->ctl == "T" ? TEXT("  (TWR)") : TEXT("  (GND)")));
			bFound = true;
			break;
		}
	if (!bFound) return false;
	OutColor = bDep ? FLinearColor(1.f, 0.7f, 0.25f) : FLinearColor(0.45f, 0.68f, 1.f);
	if (Cs == W->Selected()) OutColor = FLinearColor(0.3f, 1.f, 0.75f);
	OutColor.A = bYours ? 1.f : 0.55f;
	return true;
}

void SATCHud::RebuildStrips()
{
	if (!Strips.IsValid() || !World.IsValid()) return;
	TArray<FString> Keys;
	for (auto& F : World->Sim.C) Keys.Add(AtcToF(F->cs));
	for (auto& F : World->Sim.P) if (F->st != "parked") Keys.Add(AtcToF(F->cs));
	if (Keys == StripKeys) return;
	StripKeys = Keys;
	Strips->ClearChildren();
	TWeakObjectPtr<AATCWorld> W = World;
	for (const FString& Cs : Keys)
	{
		Strips->AddSlot().AutoHeight().Padding(0, 2)
		[
			SNew(SBox).MinDesiredHeight(38)
			[
				SNew(SButton)
				.ContentPadding(FMargin(6, 3))
				.OnClicked_Lambda([W, Cs]() { if (W.IsValid()) W->Select(Cs); return FReply::Handled(); })
				[
					SNew(STextBlock).Font(HudFont(9))
					.Text_Lambda([W, Cs]()
					{
						FString T; FLinearColor C;
						return StripInfo(W.Get(), Cs, T, C) ? FText::FromString(T) : FText::GetEmpty();
					})
					.ColorAndOpacity_Lambda([W, Cs]()
					{
						FString T; FLinearColor C = FLinearColor::White;
						StripInfo(W.Get(), Cs, T, C);
						return FSlateColor(C);
					})
				]
			]
		];
	}
}

void SATCHud::RebuildLog()
{
	if (!LogBox.IsValid() || !World.IsValid()) return;
	LogBox->ClearChildren();
	for (const TPair<FString, FString>& L : World->Log)
	{
		const bool bDim = L.Key.StartsWith(TEXT("("));
		const bool bYou = L.Key == TEXT("You");
		FLinearColor C = bYou ? FLinearColor(0.55f, 1.f, 0.7f) : (bDim ? FLinearColor(0.6f, 0.62f, 0.66f, 0.8f) : FLinearColor(0.92f, 0.94f, 0.97f));
		LogBox->AddSlot()
		[
			SNew(STextBlock).AutoWrapText(true).Font(HudFont(10)).ColorAndOpacity(C)
			.Text(FText::FromString(FString::Printf(TEXT("%s: %s"), *L.Key, *L.Value)))
		];
	}
	LogBox->ScrollToEnd();
}

void SATCHud::Tick(const FGeometry& Geo, const double Time, const float Dt)
{
	SCompoundWidget::Tick(Geo, Time, Dt);
	if (!World.IsValid()) return;
	// strip rows follow flights coming and going; their text updates live
	StripTimer += Dt;
	if (World->StripSerial != SeenStrips || StripTimer > 1.f)
	{
		SeenStrips = World->StripSerial;
		StripTimer = 0.f;
		RebuildStrips();
		const FString Key = World->Selected() + (World->Sim.FindRadar(AtcToS(World->Selected())) ? TEXT("R") : TEXT("T"));
		if (Key != ButtonsFor) { ButtonsFor = Key; RebuildButtons(); }
	}
	if (World->LogSerial != SeenLog)
	{
		SeenLog = World->LogSerial;
		RebuildLog();
	}
	if (Radar.IsValid()) Radar->SetVisibility(World->bRadar ? EVisibility::Visible : EVisibility::Collapsed);
}

#undef LOCTEXT_NAMESPACE
