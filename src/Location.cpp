#include <stdio.h>
#include "Location.h"
#include "repast_hpc/AgentId.h"
#include "repast_hpc/SharedDiscreteSpace.h"
#include "repast_hpc/Properties.h"
#include "repast_hpc/Point.h"
#include "repast_hpc/Random.h"
#include <vector>
#include <algorithm>

Location::Location(repast::AgentId FieldID, double soilQual, double vegStart){
	LocationID = FieldID;
	soilQuality = 1 + soilQual;
	initialSoilQuality = soilQuality;
	vegetationStart = vegStart;
	vegetation = 0;            // set once the zone is known (setZones)
	isWater = false;
	state = 0;
}

Location::Location(){
	isWater = false;
	vegetationStart = 1.0;
	vegetation = 0;
}

Location::~Location() {}

void Location::setZones(int z, int mz){
	zone = z;
	maizeZone = mz;
	vegetation = isValley() ? vegetationStart : 0.0;   // valley tiles start with vegetation
}

void Location::setState(int s){
	state = s;
}

//get expected field harvest
int Location::getExpectedYield(){
	return expectedHarvest;
}

//get expected soil quality
double Location::getSoilQuality(){
	return soilQuality;
}

void Location::updateSoilQuality(double degradationRate,
                                 double recoveryRate,
                                 double minSoilQuality)
{
    if (state == 2)
    {
        soilQuality = soilQuality - degradationRate;

        if (soilQuality < minSoilQuality)
        {
            soilQuality = minSoilQuality;
        }
    }
    else if (state == 0)
    {
        if (soilQuality < initialSoilQuality)
        {
            soilQuality = soilQuality + recoveryRate;

            if (soilQuality > initialSoilQuality)
            {
                soilQuality = initialSoilQuality;
            }
        }
    }
}

int Location::getZone(){
	return zone; 
}

int Location::getMaizeZone(){
	return maizeZone; 
}

bool Location::getWater(){
	return isWater; 
}

int Location::getState(){
	return state; 
}


//calculate harvest of the field
void Location::calculateYield(int y, double Ha, double gen)
{
	//y is YieldLevel, Ha is Harvest Adjust and q is soil quality
	double baseYield = y * soilQuality * Ha;
	expectedHarvest = baseYield*(1+gen);
}

// prey on this tile eat part of the crop: returns the kg lost
double Location::cropDamage(double rate, double maxLoss, double preyCap)
{
	if (rate <= 0 || preyCap <= 0 || expectedHarvest <= 0) return 0.0;
	double lossFraction = std::min(maxLoss, rate * prey / preyCap);   // more prey -> bigger share lost, capped
	double lost = expectedHarvest * lossFraction;
	expectedHarvest = (int)(expectedHarvest - lost + 0.5);            // expectedHarvest is an int (kg)
	return lost;
}

void Location::checkWater(bool existStreams, bool existAlluvium, int x, int y, int year)
{
	isWater = false;
	for(std::vector<WaterSource>::iterator it = waterSources.begin(); it != waterSources.end(); ++it)
	{
		if(it->waterType == 1)
		{
			if((existAlluvium == 1) && ((zone == 5) or (zone == 4) or (zone == 8) or (zone == 2)))
			{
				isWater = true;
				return;
			}
			else if((existStreams == 1) && (zone == 2))
			{
				isWater = true;
				return;
			}

			//for these locations: (location 72 114) (location 70 113) (location 69 112)	(location 68 111) (location 67 110) (location 66 109) (location 65 108) (location 65 107))
			if (((x==72)&&(y==114))or((x==70)&&(y==113))or((x==69)&&(y==112))or((x==68)&&(y==111))or((x==67)&&(y==110))or((x==66)&&(y==109))or((x==65)&&(y==108))or((x==65)&&(y==107)))
			{
				isWater = true;
				return;
			}
		}
		else if(it->waterType == 2)
		{
			isWater = true;
			return;
		}
		else if(it->waterType == 3)
		{
			if((year >= it->startYear) && (year <= it->endYear))
			{
				isWater = true;
				return;
			}
		}
	}
}

void Location::addWaterSource(int waterType, int startYear, int endYear)
{
	waterSources.push_back({waterType, startYear, endYear});
}


//need to add the soil quality to the vegitation of the model

// reactive environment: one year of vegetation growth on this tile
// f = wetness factor (0.75 .. 1.40), grazing = how full the tile is of prey (0 .. 1)
// with the soil feature on, regrowth is scaled by soil quality (poorer soil regrows more slowly)
void Location::growVegetation(double f, const ReactiveParams& p, double grazing)
{
	double q = p.soilAffectsVeg ? soilQuality : 1.0;   // soil feature off -> no soil effect

	double v = vegetation
	         + p.vegGrowth * f * q * vegetation * (1.0 - vegetation)   // logistic regrowth
	         - p.vegGrazing * grazing * vegetation;                     // eaten by prey
	vegetation = std::min(1.0, std::max(0.01, v));                      // keep 0.01 .. 1
}

// one year of prey breeding on this tile; how many it can hold depends on its vegetation
void Location::growPrey(const ReactiveParams& p)
{
	double K = p.preyCap * vegetation;               // room for prey on this tile
	if (K <= 0) { prey = 0; return; }
	prey = (1.0 + p.preyGrowth) * prey / (1.0 + p.preyGrowth * prey / K);
}

// one year of predators on this tile: they eat prey, breed from what they eat, some die, a few arrive
void Location::huntPrey(const ReactiveParams& p, double immigrants)
{
	double perPredator = p.predAttack * prey / (1.0 + p.predAttack * prey / p.predMaxKill);   // prey each predator eats
	double eaten = std::min(prey, perPredator * predators);                                    // can't eat more than there are
	prey -= eaten;
	predators += p.predConversion * eaten - p.predMortality * predators + immigrants;
	predators = std::max(0.0, predators);
}


