"""Initialise la table MarketOffer depuis le CATALOG statique :
chaque plan de chaque fournisseur devient une ligne alimentable
ensuite via POST /market-offers/ ou import_market_offers.
Idempotent (update_or_create sur la clé naturelle)."""
from django.core.management.base import BaseCommand

from api.catalog import CATALOG
from api.models import MarketOffer


class Command(BaseCommand):
    help = "Peuple MarketOffer depuis le catalogue statique."

    def handle(self, *args, **options):
        created = updated = 0
        for p in CATALOG:
            for plan in p.get("plans") or []:
                _, was_created = MarketOffer.objects.update_or_create(
                    provider=p["name"],
                    plan_label=plan["label"],
                    currency=plan["currency"],
                    cycle=plan.get("cycle", "monthly"),
                    defaults={
                        "category": p["category"],
                        "amount": plan["amount"],
                        "countries": p.get("countries") or ["*"],
                        "source": "catalog",
                    },
                )
                created += was_created
                updated += not was_created
        self.stdout.write(
            self.style.SUCCESS(
                f"MarketOffer : {created} créée(s), "
                f"{updated} mise(s) à jour."
            )
        )
