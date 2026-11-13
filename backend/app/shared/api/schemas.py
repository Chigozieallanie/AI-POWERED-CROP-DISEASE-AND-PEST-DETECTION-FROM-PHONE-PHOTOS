from pydantic import BaseModel


class CreatedOut(BaseModel):
    id: int
