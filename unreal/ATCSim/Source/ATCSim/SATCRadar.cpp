#include "SATCRadar.h"
#include "ATCUtil.h"
#include "ATCWorld.h"
#include "Rendering/DrawElements.h"
#include "Styling/CoreStyle.h"

void SATCRadar::Construct(const FArguments& InArgs)
{
	World = InArgs._World;
}

FVector2D SATCRadar::ToScreen(const FVector2D& Size, double X, double Y) const
{
	return Size * 0.5 + FVector2D((X - Pan.X) * Scale, -(Y - Pan.Y) * Scale);
}

static void RadarLine(FSlateWindowElementList& Out, int32 Layer, const FGeometry& Geo, const FVector2D& A, const FVector2D& B, const FLinearColor& C, float W = 1.f)
{
	TArray<FVector2D> P;
	P.Add(A);
	P.Add(B);
	FSlateDrawElement::MakeLines(Out, Layer, Geo.ToPaintGeometry(), P, ESlateDrawEffect::None, C, true, W);
}

static void RadarLabel(FSlateWindowElementList& Out, int32 Layer, const FGeometry& Geo, const FVector2D& At, const FString& Text, const FLinearColor& C, int32 Size = 9)
{
	FSlateDrawElement::MakeText(Out, Layer, Geo.ToPaintGeometry(FVector2D(400, 40), FSlateLayoutTransform(At)), Text,
		FCoreStyle::GetDefaultFontStyle("Mono", Size), ESlateDrawEffect::None, C);
}

int32 SATCRadar::OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Cull, FSlateWindowElementList& Out,
	int32 LayerId, const FWidgetStyle& Style, bool bParentEnabled) const
{
	const FVector2D Size = Geo.GetLocalSize();
	FSlateDrawElement::MakeBox(Out, LayerId, Geo.ToPaintGeometry(), FCoreStyle::Get().GetBrush("WhiteBrush"), ESlateDrawEffect::None,
		FLinearColor(0.01f, 0.03f, 0.03f, 0.92f));
	const AATCWorld* W = World.Get();
	if (!W || !W->Sim.ap) return LayerId;
	const atc::Sim& S = W->Sim;
	const int32 L = LayerId + 1;
	const FLinearColor Ring(0.1f, 0.3f, 0.25f), Map(0.2f, 0.45f, 0.4f), Fix(0.35f, 0.6f, 0.55f);
	// range rings every 10 NM
	for (int32 R = 1; R <= 8; ++R)
	{
		TArray<FVector2D> P;
		for (int32 i = 0; i <= 72; ++i)
		{
			const double A = i * 2.0 * UE_DOUBLE_PI / 72.0;
			P.Add(ToScreen(Size, FMath::Cos(A) * R * 18520.0, FMath::Sin(A) * R * 18520.0));
		}
		FSlateDrawElement::MakeLines(Out, L, Geo.ToPaintGeometry(), P, ESlateDrawEffect::None, Ring, true, 1.f);
	}
	// runways and extended centrelines of the arrival runways with NM ticks
	for (auto& KV : S.RW)
	{
		const atc::Runway& R = KV.second;
		RadarLine(Out, L, Geo, ToScreen(Size, R.x, R.y), ToScreen(Size, R.x + R.ux * R.len, R.y + R.uy * R.len), FLinearColor(0.8f, 0.85f, 0.85f), 2.f);
	}
	for (const std::string& Name : S.ap->arr)
	{
		auto It = S.RW.find(Name);
		if (It == S.RW.end()) continue;
		const atc::Runway& R = It->second;
		RadarLine(Out, L, Geo, ToScreen(Size, R.x, R.y), ToScreen(Size, R.x - R.ux * 20 * 1852.0, R.y - R.uy * 20 * 1852.0), Map);
		for (int32 nm = 1; nm <= 20; ++nm)
		{
			const double X = R.x - R.ux * nm * 1852.0, Y = R.y - R.uy * nm * 1852.0;
			const double T = nm % 5 == 0 ? 600.0 : 250.0;
			RadarLine(Out, L, Geo, ToScreen(Size, X - R.uy * T, Y + R.ux * T), ToScreen(Size, X + R.uy * T, Y - R.ux * T), Map);
		}
	}
	// fixes
	for (auto& KV : S.fixes)
	{
		const FVector2D P = ToScreen(Size, KV.second.x, KV.second.y);
		TArray<FVector2D> Tri = {P + FVector2D(0, -5), P + FVector2D(4.5, 3), P + FVector2D(-4.5, 3), P + FVector2D(0, -5)};
		FSlateDrawElement::MakeLines(Out, L, Geo.ToPaintGeometry(), Tri, ESlateDrawEffect::None, Fix, true, 1.f);
		RadarLabel(Out, L, Geo, P + FVector2D(6, -6), AtcToF(KV.first), Fix, 8);
	}
	// targets
	const FString Sel = W->Selected();
	auto Target = [&](const FString& Cs, double X, double Y, double AltFt, double Kt, double HdgCompass, const std::vector<atc::V2>* Trail, bool bConflict, bool bMineCol, const FString& Extra)
	{
		const FVector2D P = ToScreen(Size, X, Y);
		FLinearColor C = bMineCol ? FLinearColor(0.45f, 1.f, 0.6f) : FLinearColor(0.45f, 0.6f, 0.55f);
		if (bConflict) C = FLinearColor(1.f, 0.25f, 0.2f);
		if (Cs == Sel) C = FLinearColor(1.f, 1.f, 0.5f);
		if (Trail)
			for (const atc::V2& T : *Trail)
			{
				const FVector2D Q = ToScreen(Size, T.x, T.y);
				RadarLine(Out, L, Geo, Q - FVector2D(1.5, 0), Q + FVector2D(1.5, 0), C * 0.6f, 2.f);
			}
		TArray<FVector2D> Box = {P + FVector2D(-4, -4), P + FVector2D(4, -4), P + FVector2D(4, 4), P + FVector2D(-4, 4), P + FVector2D(-4, -4)};
		FSlateDrawElement::MakeLines(Out, L + 1, Geo.ToPaintGeometry(), Box, ESlateDrawEffect::None, C, true, 1.5f);
		// speed vector: one minute ahead
		const double H = FMath::DegreesToRadians(HdgCompass);
		const double M = Kt * 0.5144 * 60.0;
		RadarLine(Out, L + 1, Geo, P, ToScreen(Size, X + FMath::Sin(H) * M, Y + FMath::Cos(H) * M), C);
		RadarLine(Out, L + 1, Geo, P + FVector2D(5, -5), P + FVector2D(16, -16), C);
		const FString Alt = AltFt >= 6000 ? FString::Printf(TEXT("FL%03d"), (int32)(AltFt / 100.0)) : FString::Printf(TEXT("A%03d"), (int32)(AltFt / 100.0));
		RadarLabel(Out, L + 1, Geo, P + FVector2D(18, -40), FString::Printf(TEXT("%s\n%s %d\n%s"), *Cs, *Alt, (int32)Kt, *Extra), C, 9);
	};
	for (auto& F : S.C)
	{
		FString Extra = F->ils ? FString::Printf(TEXT("ILS %s"), *AtcToF(F->rw)) : (!F->dct.empty() ? AtcToF(F->dct) : (F->th >= 0 ? FString::Printf(TEXT("H%03d"), (int32)F->th) : FString()));
		Target(AtcToF(F->cs), F->pos.x, F->pos.y, F->alt, F->spd, F->hdg, &F->trail, F->conflict, S.Local("C"), Extra);
	}
	for (auto& F : S.P)
	{
		if (F->alt < 1.0) continue;
		const double Compass = FMath::Fmod(90.0 - FMath::RadiansToDegrees(F->hdg) + 720.0, 360.0);
		Target(AtcToF(F->cs), F->pos.x, F->pos.y, F->alt * 3.281, F->v / 0.5144, Compass, nullptr, false, S.Local("T"), TEXT("TWR"));
	}
	RadarLabel(Out, L + 2, Geo, FVector2D(10, 8), FString::Printf(TEXT("%s RADAR   rings 10 NM   wheel: zoom   right-drag: pan"), *AtcToF(S.ap->icao)), Fix, 9);
	return L + 2;
}

FReply SATCRadar::OnMouseButtonDown(const FGeometry& Geo, const FPointerEvent& E)
{
	if (E.GetEffectingButton() == EKeys::RightMouseButton)
	{
		bPanning = true;
		return FReply::Handled().CaptureMouse(SharedThis(this));
	}
	AATCWorld* W = World.Get();
	if (!W) return FReply::Handled();
	const FVector2D Size = Geo.GetLocalSize();
	const FVector2D M = Geo.AbsoluteToLocal(E.GetScreenSpacePosition());
	FString Best;
	double Bd = 20.0;
	auto Try = [&](const std::string& Cs, double X, double Y)
	{
		const double D = (ToScreen(Size, X, Y) - M).Size();
		if (D < Bd) { Bd = D; Best = AtcToF(Cs); }
	};
	for (auto& F : W->Sim.C) Try(F->cs, F->pos.x, F->pos.y);
	for (auto& F : W->Sim.P) if (F->alt >= 1.0) Try(F->cs, F->pos.x, F->pos.y);
	if (!Best.IsEmpty()) W->Select(Best);
	return FReply::Handled();
}

FReply SATCRadar::OnMouseButtonUp(const FGeometry& Geo, const FPointerEvent& E)
{
	if (bPanning)
	{
		bPanning = false;
		return FReply::Handled().ReleaseMouseCapture();
	}
	return FReply::Unhandled();
}

FReply SATCRadar::OnMouseMove(const FGeometry& Geo, const FPointerEvent& E)
{
	if (bPanning)
	{
		const FVector2D D = E.GetCursorDelta() / Geo.Scale;
		Pan.X -= D.X / Scale;
		Pan.Y += D.Y / Scale;
		return FReply::Handled();
	}
	return FReply::Unhandled();
}

FReply SATCRadar::OnMouseWheel(const FGeometry& Geo, const FPointerEvent& E)
{
	Scale = FMath::Clamp(Scale * (E.GetWheelDelta() > 0 ? 1.15 : 1.0 / 1.15), 0.0008, 0.08);
	return FReply::Handled();
}
