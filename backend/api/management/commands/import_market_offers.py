"""Import CSV d'offres du marché dans MarketOffer — format :

    provider,plan_label,category,amount,currency,cycle,countries,url

`countries` = codes ISO séparés par « | » (ex. CM|FR) ou *.
Idempotent : update_or_create sur la clé naturelle."""
import csv

from django.core.management.base import BaseCommand, CommandError

from api.models import MarketOffer, Subscription

CATEGORIES = {c for c, _ in Subscription.CATEGORIES}
CYCLES = {c for c, _ in Subscription.CYCLES}


class Command(BaseCommand):
    help = "Importe des offres du marché depuis un fichier CSV."

    def add_arguments(self, parser):
        parser.add_argument("csv_path")

    def handle(self, *args, **options):
        try:
            f = open(
                options["csv_path"], encoding="utf-8-sig", newline=""
            )
        except OSError as e:
            raise CommandError(f"Fichier illisible : {e}")
        created = updated = skipped = 0
        with f:
            for i, row in enumerate(csv.DictReader(f), start=2):
                try:
                    amount = float(str(row["amount"]).replace(",", "."))
                    category = (row.get("category") or "other").strip()
                    cycle = (row.get("cycle") or "monthly").strip()
                    if category not in CATEGORIES or cycle not in CYCLES:
                        raise ValueError("catégorie/cycle invalide")
                    countries = [
                        c.strip().upper()
                        for c in (row.get("countries") or "*").split("|")
                        if c.strip()
                    ]
                    _, was_created = MarketOffer.objects.update_or_create(
                        provider=row["provider"].strip(),
                        plan_label=row["plan_label"].strip(),
                        currency=(row["currency"] or "XAF").strip().upper(),
                        cycle=cycle,
                        defaults={
                            "category": category,
                            "amount": amount,
                            "countries": countries,
                            "url": (row.get("url") or "").strip(),
                            "source": "csv",
                        },
                    )
                    created += was_created
                    updated += not was_created
                except (KeyError, ValueError) as e:
                    skipped += 1
                    self.stderr.write(f"ligne {i} ignorée : {e}")
        self.stdout.write(
            self.style.SUCCESS(
                f"{created} créée(s), {updated} mise(s) à jour, "
                f"{skipped} ignorée(s)."
            )
        )
